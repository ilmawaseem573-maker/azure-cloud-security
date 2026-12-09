
mock_provider "azurerm" {}
mock_provider "kubernetes" {}

override_resource {
  target          = azurerm_virtual_network.hub
  override_during = plan
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/cloud-security-rg/providers/Microsoft.Network/virtualNetworks/hub-vnet"
  }
}

run "keyvault_hub_link_must_exist" {
  command = plan

  variables {
    subscription_id     = "00000000-0000-0000-0000-000000000000"
    location            = "central india"
    resource_group_name = "cloud-security-rg"
  }

  assert {
    condition     = azurerm_private_dns_zone_virtual_network_link.key_vault_hub.virtual_network_id == azurerm_virtual_network.hub.id
    error_message = "VirtualNetworkLinkNotFound: Virtual network 'vnet-hub' is not linked to Private DNS Zone 'privatelink.vaultcore.azure.net'. Azure Firewall resolves the Key Vault FQDN through the Hub VNet, so it receives the public IP instead of the private endpoint IP. Application rule traffic from AKS to Key Vault will be dropped (public network access is disabled)."
  }
}

run "federated_subject_must_match_service_account" {
  command = plan

  variables {
    subscription_id     = "00000000-0000-0000-0000-000000000000"
    location            = "central india"
    resource_group_name = "cloud-security-rg"
  }

  assert {
    condition     = azurerm_federated_identity_credential.app.subject == "system:serviceaccount:${kubernetes_service_account_v1.secure_app.metadata[0].namespace}:${kubernetes_service_account_v1.secure_app.metadata[0].name}"
    error_message = "AADSTS70021: No matching federated identity record found. The federated credential subject does not match the Kubernetes service account used by the pod, so the token exchange will fail and the pod cannot read Key Vault secrets."
  }
}

  run "shopping_deployment_must_reference_existing_secret_provider_class" {
  command = plan

  variables {
    subscription_id     = "00000000-0000-0000-0000-000000000000"
    location            = "central india"
    resource_group_name = "cloud-security-rg"
  }

  assert {
    condition     = kubernetes_deployment_v1.shopping_app.spec[0].template[0].spec[0].volume[0].csi[0].volume_attributes["secretProviderClass"] == kubernetes_manifest.shopping_app_keyvault.manifest.metadata.name
    error_message = "FailedMount: SecretProviderClass not found. The pod references a SecretProviderClass that does not exist, so the CSI driver cannot mount the Key Vault secret and the pod will stay in ContainerCreating."
  }

  }
  run "pod_cidr_must_not_overlap_private_endpoint_subnet" {
  command = plan

  variables {
    subscription_id     = "00000000-0000-0000-0000-000000000000"
    location            = "central india"
    resource_group_name = "cloud-security-rg"
  }

  assert {
    condition     = var.aks_pod_cidr != var.private_endpoint_subnet_prefix
    error_message = "AKS pod CIDR ${var.aks_pod_cidr} overlaps with the Key Vault private endpoint subnet ${var.private_endpoint_subnet_prefix}. The private endpoint IP falls inside the pod range, so the node keeps the traffic inside the cluster and requests to Key Vault will time out."
  }
  }

  
  run "service_selectors_must_match_their_pod_labels" {
  command = plan

  variables {
    subscription_id     = "00000000-0000-0000-0000-000000000000"
    location            = "central india"
    resource_group_name = "cloud-security-rg"
  }

  assert {
    condition     = kubernetes_service_v1.food_app.spec[0].selector["app"] == kubernetes_deployment_v1.secure_app.spec[0].template[0].metadata[0].labels["app"]
    error_message = "The food Service selector does not match the food deployment pod labels. The Service has no endpoints, so ingress traffic cannot reach any food pod."
  }

  assert {
    condition     = kubernetes_service_v1.shopping_app.spec[0].selector["app"] == kubernetes_deployment_v1.shopping_app.spec[0].template[0].metadata[0].labels["app"]
    error_message = "The shopping Service selector does not match the shopping deployment pod labels. The Service has no endpoints, so ingress traffic cannot reach any shopping pod."
  }


}



