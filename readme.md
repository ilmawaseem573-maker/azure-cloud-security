# Azure Hub-and-Spoke Cloud Security (Private AKS)

A Terraform-based Azure cloud security portfolio project that models a hub-and-spoke network for two application workloads (Food and Shopping), a private Azure Kubernetes Service (AKS) cluster, controlled outbound egress, private Key Vault access, workload identity, persistent storage, and centralized monitoring with Log Analytics.

> **Project status:** Code-only intended architecture. It has not been deployed to Azure or live-validated. Passing Terraform formatting, validation, and mock tests does not prove runtime connectivity or production readiness.

## Architecture

![Secure Azure Cloud Architecture — Food & Shopping](docs/architecture.png)

The editable source diagram is available at [`docs/architecture.drawio`](docs/architecture.drawio).

## Design overview

### Network layout

The design separates shared security services, application workloads, and data access into three virtual networks connected through VNet peering:

| Network | Address space | Purpose |
|---|---|---|
| Hub VNet | `192.168.0.0/22` | Shared security services, including Azure Firewall |
| Application Spoke VNet | `172.16.0.0/22` | Application Gateway and private AKS workloads |
| Data Spoke VNet | `192.168.12.0/22` | Private access to data services such as Azure Key Vault |
| Private endpoint subnet | `192.168.12.0/26` | Key Vault private endpoint (inside the Data Spoke) |
| Pod CIDR (AKS overlay) | `10.244.0.0/16` | Pod IPs. Must not overlap any VNet or subnet the pods talk to |

### Inbound web traffic

1. A user opens the Food or Shopping hostname.
2. The hostname's DNS record is intended to resolve to the Application Gateway public IP.
3. Application Gateway with WAF handles incoming web traffic.
4. Kubernetes Ingress defines host-based routing to the appropriate Kubernetes Service.
5. The Application Gateway Ingress Controller (AGIC) reads Ingress and Kubernetes endpoint information and manages Application Gateway routing configuration.

The hostnames in the Terraform variables (for example, `food.example.com` and `shopping.example.com`) are placeholders. Real DNS records are not configured by these example hostnames alone.

### AGIC and Ingress

- `kubernetes_ingress_v1` defines host/path rules for Food and Shopping.
- The AKS `ingress_application_gateway` add-on links AGIC to the existing Application Gateway.
- AGIC manages the Application Gateway configuration needed by the Ingress rules, including listeners, routing rules, and backend targets.
- The diagram represents the intended routing design; actual backend targets and traffic flow require deployment verification.

### Outbound traffic and Azure Firewall

The AKS subnet is associated with a route table whose default IPv4 route (`0.0.0.0/0`) points to the Azure Firewall private IP as a virtual appliance next hop. A separate route keeps traffic for the Application Gateway subnet local to the VNet. Example Firewall Policy rules include:

- Allowing selected AKS platform FQDN-tag traffic over HTTPS/443.
- Allowing `login.microsoftonline.com` over HTTPS/443.
- Allowing the Key Vault, Azure Monitor, Azure management API, and container registry FQDNs over HTTPS/443.
- Denying direct TCP/25 SMTP traffic from the AKS subnet.
- Denying traffic to a documentation/test destination IP supplied through a variable.

These are example rules, not a complete AKS egress allow-list. Before deployment, verify AKS outbound type, Firewall DNS/FQDN handling, required Microsoft endpoints and ports, return paths, and all AKS-specific outbound dependencies.

### Identity and Key Vault access

The design uses a Kubernetes ServiceAccount and federated identity for Microsoft Entra Workload Identity, with a User Assigned Managed Identity (UAMI) authorized to read application secrets from Azure Key Vault. A Private Endpoint and Private DNS configuration are intended to provide private network access to Key Vault.

Actual federation, RBAC, private DNS resolution, and secret retrieval must be tested after deployment.

### Persistent storage

The project models persistent storage for AKS using Azure managed disk and Kubernetes PersistentVolume (PV) / PersistentVolumeClaim (PVC), with the intended `ReadWriteOnce` access mode and `Retain` reclaim behavior. Disk provisioning, attachment, and mount behavior are not live-validated.

## End-to-end flow (intended design)

> This describes the intended behavior of the Terraform configuration. It has not been deployed or observed in a live environment. Items marked "to verify" need deployment testing.

### 1. Request flow: from the user to the pod

1. **A request arrives at the Application Gateway.** The WAF inspects it first. Currently only an HTTP/80 listener is configured. HTTPS/TLS is not yet configured.
2. **The Application Gateway matches the hostname.** AGIC reads the Ingress rulebook and configures the gateway with these host and path rules. AGIC is the controller, not part of the traffic path. The gateway itself matches the hostname and picks the backend.
3. **The Service provides the backend pods.** The Service uses its `selector` to find the running pods with the matching label. These pods are the Service endpoints, which AGIC uses as backend targets (to verify: pod IP reachability in Azure CNI Overlay mode).
4. **The network policy checks the source, like a guard at the pod's gate.** It allows traffic only if the source is the Application Gateway subnet. If it is, the request reaches the pod on the container's target port.
5. **The request reaches the application.** The pod serves the website content back to the user.

### 2. Identity flow: how the pod proves who it is

1. **The ServiceAccount is the pod's ID card.** It is linked to a User Assigned Managed Identity (UAMI) through the `azure.workload.identity/client-id` annotation. The role assignments on that UAMI decide which Azure resources the pod may talk to, and what it may do there.
2. **The pod gets a signed note from its cluster**: "I belong to this cluster." The cluster's OIDC issuer signs it, like a stamp.
3. **The pod takes this note to Microsoft Entra ID**, the security officer.
4. **Entra ID checks its register**, which is the federated identity credential. It matches the issuer and the subject (`system:serviceaccount:<namespace>:<service-account>`). If they match, Entra ID trusts the pod and issues an access token, the entry pass.

### 3. Secret retrieval flow: how the pod gets the database password

1. **Key Vault's public front gate is closed** (`public_network_access_enabled = false`), so it cannot be reached from the internet.
2. **The pod asks its phone book (private DNS) for the address.** The Key Vault private DNS zone returns the private IP of the Private Endpoint, the secret path into the vault. The request leaves the AKS subnet through the UDR and Azure Firewall toward the Data Spoke. For the firewall to resolve the Key Vault name to the private IP as well, the Hub VNet must also be linked to the private DNS zone (to verify).
3. **Key Vault checks the Entra token, not the ServiceAccount.** If the UAMI has the right RBAC role on the secret, Key Vault allows access.
4. **The Secrets Store CSI driver does the fetching.** It runs as a DaemonSet on the node, not inside the pod. It fetches the secret when the pod's volume is mounted, before the container starts.
5. **The SecretProviderClass tells the driver what to fetch.** The vault holds many secrets. This manifest names the Key Vault, the tenant, the identity, and exactly which secret to take.
6. **The driver mounts the secret as a file** in the pod's folder (`/mnt/secrets-store`). The application reads the password from there.

If the pod references a SecretProviderClass that does not exist, the volume cannot mount and the pod stays in `ContainerCreating` (see casebook Case 03).

```text
User -> WAF / Application Gateway -> (AGIC configures the gateway) -> Pod
Pod  -> Entra ID (token) -> Private DNS -> Private Endpoint -> Key Vault -> secret file in pod
```

## Monitoring and logging

A single Log Analytics workspace (`PerGB2018` pricing tier, 30-day retention) collects logs and metrics from the main components. The idea is simple: when something fails, there should be one place to look.

| Source | What is collected | What it helps answer |
|---|---|---|
| Azure Firewall | All log categories and metrics, sent to resource-specific tables | Which outbound requests were allowed or denied, and by which rule |
| Application Gateway (WAF) | All log categories and metrics | Which inbound requests the WAF blocked or flagged, and by which rule |
| Key Vault | Audit logs and metrics | Who read which secret, and when |
| AKS control plane | All log categories and metrics (including Kubernetes audit logs) | Who changed what in the cluster |
| AKS workloads | Azure Monitor agent (`oms_agent`) connected to the workspace | Node and pod health and container logs |

The Firewall rules allow the Azure Monitor endpoints the AKS agent needs, so the agent can send data through the egress path.

Example query to see Key Vault traffic that the firewall processed (to verify after deployment):

```kusto
AZFWApplicationRule
| where Fqdn endswith "vault.azure.net"
| project TimeGenerated, SourceIp, Fqdn, Action, Rule, RuleCollection
| order by TimeGenerated desc
```

Limitations:

- Not deployed, so no real logs have been seen. Log content, table names, and volume must be verified after deployment.
- 30-day retention may be too short for audit or compliance needs. Adjust it to your requirements.
- Kubernetes audit logs and firewall logs can be high volume and add cost. Review the categories and the budget before production.
- There are no alert rules or dashboards yet. Logs are collected, but nobody is notified.

## Security design goals

- Keep AKS private rather than exposing the Kubernetes API publicly.
- Use WAF at the Application Gateway layer for inbound web request inspection.
- Use Azure Firewall Policy and UDR for controlled outbound network traffic.
- Use managed identity and Workload Identity instead of embedding application credentials.
- Access Key Vault through a Private Endpoint and private DNS.
- Keep application workloads separated from shared security and data access components.
- Collect firewall, WAF, Key Vault, and AKS logs in one workspace for investigation and audit.

## Validation performed

The project is designed to be reviewed without requiring an Azure deployment. The following local checks have been used in the development workflow:

```bash
terraform fmt -check -recursive
terraform validate
terraform test
```

These checks validate formatting, Terraform configuration, and the configured tests. They do **not** verify live Azure resources, DNS, Gateway routing, Firewall behavior, Pod connectivity, logging, or application functionality.

### Terraform tests (mock providers)

| Test | What it protects |
|---|---|
| `keyvault_hub_link_must_exist` | Key Vault private DNS zone is linked to the hub VNet |
| `federated_subject_must_match_service_account` | Federated credential subject matches the Kubernetes service account |
| `shopping_deployment_must_reference_existing_secret_provider_class` | Pod references an existing SecretProviderClass |
| `pod_cidr_must_not_overlap_private_endpoint_subnet` | Pod CIDR does not overlap the private endpoint subnet |
| `service_selectors_must_match_their_pod_labels` | Each Service selects its own app's pods |

Run them with `terraform init` and `terraform test`. No Azure subscription is needed.

## Casebook

Fault-injection cases built on this project (fault, detection, fix, regression test) are in the casebook: `../azure-hub-spoke-security-casebook`. In every case the runtime impact is predicted, not observed.

## Before a real deployment

- Configure real Food and Shopping domain names and DNS records.
- Configure an HTTPS listener on port 443 and TLS certificates if HTTPS is required; the current Application Gateway code configures HTTP/80 and does not yet configure HTTPS/TLS.
- Confirm AGIC identity permissions and the required scopes; avoid unnecessary permissions.
- Verify compatibility of the selected AKS networking mode, AGIC version, Application Gateway subnet sizing, and Pod backend reachability.
- Verify AKS `outbound_type`, UDR behavior, Firewall DNS proxy/FQDN rules, required egress destinations, and return routing.
- Confirm private DNS resolution (including from the Hub VNet) and workload identity authorization for Key Vault.
- Add NSGs on the AKS, Application Gateway, and private endpoint subnets.
- Add default-deny Kubernetes network policies.
- Link the AKS private DNS zone to any VNet that runs `kubectl` or pipelines, and confirm the runner can reach the private API server.
- Review log categories, retention, and cost, and add alert rules.
- Test PV/PVC provisioning and application mounts.
- Deploy and run end-to-end traffic and security tests before describing the design as production-ready.

## Important note

This repository documents an intended architecture and Terraform configuration for learning and portfolio review. It should not be interpreted as evidence of a deployed, production-ready environment until the outstanding checks and end-to-end tests have been completed.