
terraform {

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }

    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.0"
    }
  }
}

provider "azurerm" {
  features {}
  subscription_id = "00000000-0000-0000-0000-000000000000"
}

resource "azurerm_resource_group" "main" {
  name     = var.resource_group_name
  location = var.location
}

resource "azurerm_virtual_network" "hub" {
  name                = var.hub_vnet_name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  address_space       = var.hub_vnet_address_space
}
resource "azurerm_virtual_network" "app_spoke" {
  name                = var.app_vnet_name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  address_space       = var.app_vnet_address_space
}

resource "azurerm_virtual_network" "data_spoke" {
  name                = var.data_vnet_name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  address_space       = var.data_vnet_address_space
}
resource "azurerm_subnet" "firewall" {
  name                 = var.firewall_subnet_name
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = [var.firewall_subnet_prefix]
}
resource "azurerm_subnet" "appgw" {
  name                 = var.appgw_subnet_name
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.app_spoke.name
  address_prefixes     = [var.appgw_subnet_prefix]
}

resource "azurerm_subnet" "aks" {
  name                 = var.aks_subnet_name
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.app_spoke.name
  address_prefixes     = [var.aks_subnet_prefix]
}
resource "azurerm_subnet" "private_endpoints" {
  name                              = var.private_endpoint_subnet_name
  resource_group_name               = azurerm_resource_group.main.name
  virtual_network_name              = azurerm_virtual_network.data_spoke.name
  address_prefixes                  = [var.private_endpoint_subnet_prefix]
  private_endpoint_network_policies = "RouteTableEnabled"
}

resource "azurerm_virtual_network_peering" "hub_to_app" {
  name                      = var.hub_app_peering_name
  resource_group_name       = azurerm_resource_group.main.name
  virtual_network_name      = azurerm_virtual_network.hub.name
  remote_virtual_network_id = azurerm_virtual_network.app_spoke.id
  allow_forwarded_traffic   = true
}

resource "azurerm_virtual_network_peering" "app_to_hub" {
  name                      = var.app_hub_peering_name
  resource_group_name       = azurerm_resource_group.main.name
  virtual_network_name      = azurerm_virtual_network.app_spoke.name
  remote_virtual_network_id = azurerm_virtual_network.hub.id
  allow_forwarded_traffic   = true
}

resource "azurerm_virtual_network_peering" "hub_to_data" {
  name                      = var.hub_data_peering_name
  resource_group_name       = azurerm_resource_group.main.name
  virtual_network_name      = azurerm_virtual_network.hub.name
  remote_virtual_network_id = azurerm_virtual_network.data_spoke.id
  allow_forwarded_traffic   = true
}

resource "azurerm_virtual_network_peering" "data_to_hub" {
  name                      = var.data_hub_peering_name
  resource_group_name       = azurerm_resource_group.main.name
  virtual_network_name      = azurerm_virtual_network.data_spoke.name
  remote_virtual_network_id = azurerm_virtual_network.hub.id
  allow_forwarded_traffic   = true
}

resource "azurerm_kubernetes_cluster" "aks" {
  name                = var.aks_name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  dns_prefix          = var.aks_dns_prefix

  private_cluster_enabled = true
  private_dns_zone_id     = azurerm_private_dns_zone.aks.id

  oidc_issuer_enabled       = true
  workload_identity_enabled = true



  default_node_pool {
    name           = "system"
    node_count     = var.aks_node_count
    vm_size        = var.aks_vm_size
    vnet_subnet_id = azurerm_subnet.aks.id
  }

  identity {
    type = "UserAssigned"
    identity_ids = [
      azurerm_user_assigned_identity.aks.id
    ]
  }

  key_vault_secrets_provider {
    secret_rotation_enabled = true
  }


  oms_agent {
    log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id
  }


  ingress_application_gateway {
    gateway_id = azurerm_application_gateway.main.id
  }




  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    network_policy      = "azure"
    outbound_type       = "userDefinedRouting"
    pod_cidr            = var.aks_pod_cidr
    service_cidr        = var.aks_service_cidr
    dns_service_ip      = var.aks_dns_service_ip
    load_balancer_sku   = "standard"
  }
  depends_on = [
    azurerm_role_assignment.aks_dns,
    azurerm_role_assignment.aks_subnet_network,
    azurerm_role_assignment.aks_route_table_network,
    azurerm_subnet_route_table_association.aks,
    azurerm_firewall_policy_rule_collection_group.outbound_security,
  ]

}


resource "azurerm_private_dns_zone" "aks" {
  name                = var.aks_private_dns_zone_name
  resource_group_name = azurerm_resource_group.main.name
}

resource "azurerm_private_dns_zone_virtual_network_link" "aks" {
  name                  = var.aks_private_dns_link_name
  resource_group_name   = azurerm_resource_group.main.name
  private_dns_zone_name = azurerm_private_dns_zone.aks.name
  virtual_network_id    = azurerm_virtual_network.app_spoke.id
  registration_enabled  = false
}

resource "azurerm_user_assigned_identity" "aks" {
  name                = var.aks_identity_name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
}


resource "azurerm_role_assignment" "aks_dns" {
  scope                = azurerm_private_dns_zone.aks.id
  role_definition_name = var.aks_dns_role_name
  principal_id         = azurerm_user_assigned_identity.aks.principal_id
}

resource "azurerm_role_assignment" "aks_subnet_network" {
  scope                = azurerm_subnet.aks.id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_user_assigned_identity.aks.principal_id
}

resource "azurerm_role_assignment" "aks_route_table_network" {
  scope                = azurerm_route_table.aks.id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_user_assigned_identity.aks.principal_id
}



data "azurerm_client_config" "current" {}

resource "azurerm_key_vault" "data" {
  name                = var.key_vault_name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tenant_id           = "00000000-0000-0000-0000-000000000000"
  sku_name            = var.key_vault_sku

  enabled_for_deployment          = var.key_vault_enabled_for_deployment
  enabled_for_disk_encryption     = false
  enabled_for_template_deployment = false

  rbac_authorization_enabled    = true
  public_network_access_enabled = false
  purge_protection_enabled      = true
  soft_delete_retention_days    = 7
}

resource "azurerm_key_vault_secret" "database_password" {
  name         = var.database_secret_name
  value        = var.database_secret_value
  key_vault_id = azurerm_key_vault.data.id
  depends_on = [
    azurerm_role_assignment.key_vault_secrets_user,
    azurerm_private_endpoint.key_vault,
  ]
}

resource "azurerm_key_vault_secret" "shopping_database_password" {
  name         = var.shopping_secret_name
  value        = var.shopping_secret_value
  key_vault_id = azurerm_key_vault.data.id

  depends_on = [
    azurerm_role_assignment.key_vault_secrets_user,
    azurerm_private_endpoint.key_vault,
  ]
}


resource "azurerm_role_assignment" "key_vault_secrets_user" {
  scope                = azurerm_key_vault.data.id
  role_definition_name = var.key_vault_secrets_role_name
  principal_id         = data.azurerm_client_config.current.object_id
}





resource "azurerm_private_endpoint" "key_vault" {
  name                = var.key_vault_private_endpoint_name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  subnet_id = azurerm_subnet.private_endpoints.id

  private_service_connection {
    name                           = var.key_vault_private_connection_name
    private_connection_resource_id = azurerm_key_vault.data.id
    subresource_names              = [var.key_vault_private_service_name]
    is_manual_connection           = false
  }
  private_dns_zone_group {
    name = var.key_vault_private_dns_zone_group_name

    private_dns_zone_ids = [
      azurerm_private_dns_zone.key_vault.id
    ]
  }
}



resource "azurerm_private_dns_zone" "key_vault" {
  name                = var.key_vault_private_dns_zone_name
  resource_group_name = azurerm_resource_group.main.name
}



resource "azurerm_private_dns_zone_virtual_network_link" "key_vault_app_spoke" {
  name                  = var.key_vault_private_dns_link_name
  resource_group_name   = azurerm_resource_group.main.name
  private_dns_zone_name = azurerm_private_dns_zone.key_vault.name
  virtual_network_id    = azurerm_virtual_network.app_spoke.id
  registration_enabled  = false
}

 resource "azurerm_private_dns_zone_virtual_network_link" "key_vault_hub" {
  name                  = "link-keyvault-hub"
  resource_group_name   = azurerm_resource_group.main.name 
  private_dns_zone_name = azurerm_private_dns_zone.key_vault.name
  virtual_network_id    = azurerm_virtual_network.hub.id
  registration_enabled  = false
} 



resource "kubernetes_namespace_v1" "secure_app" {
  metadata {
    name = var.app_namespace_name
  }
}


resource "kubernetes_deployment_v1" "secure_app" {
  metadata {
    name      = var.app_deployment_name
    namespace = kubernetes_namespace_v1.secure_app.metadata[0].name

    labels = {
      app = var.app_deployment_name
    }
  }

  spec {
    replicas = var.app_replica_count

    selector {
      match_labels = {
        app = var.app_deployment_name
      }
    }

    template {
      metadata {
        labels = {
          app                           = var.app_deployment_name
          "azure.workload.identity/use" = "true"
        }
      }

      spec {
        service_account_name = kubernetes_service_account_v1.secure_app.metadata[0].name



        affinity {
          pod_affinity {
            required_during_scheduling_ignored_during_execution {
              label_selector {
                match_labels = {
                  app = var.app_deployment_name
                }
              }

              topology_key = "kubernetes.io/hostname"
            }
          }

          pod_anti_affinity {
            required_during_scheduling_ignored_during_execution {
              label_selector {
                match_labels = {
                  app = "shopping-app"
                }
              }

              topology_key = "kubernetes.io/hostname"
            }
          }
        }

        container {
          name  = var.app_container_name
          image = var.app_container_image

          port {
            container_port = var.app_container_port
          }


          volume_mount {
            name       = "keyvault-secrets"
            mount_path = "/mnt/secrets-store"
            read_only  = true
          }


          volume_mount {
            name       = "app-data"
            mount_path = "/app/data"
          }
        }


        volume {
          name = "keyvault-secrets"

          csi {
            driver    = "secrets-store.csi.k8s.io"
            read_only = true

            volume_attributes = {
              secretProviderClass = kubernetes_manifest.secure_app_keyvault.manifest.metadata.name
            }
          }
        }


        volume {
          name = "app-data"

          persistent_volume_claim {
            claim_name = var.app_pvc_name
          }
        }
      }
    }
  }

  depends_on = [
    kubernetes_service_account_v1.secure_app,
    kubernetes_manifest.secure_app_keyvault,
    kubernetes_persistent_volume_claim.app_data
  ]
}


resource "kubernetes_deployment_v1" "shopping_app" {
  metadata {
    name      = var.shopping_deployment_name
    namespace = kubernetes_namespace_v1.secure_app.metadata[0].name

    labels = {
      app = var.shopping_deployment_name
    }
  }

  spec {
    replicas = var.shopping_replica_count

    selector {
      match_labels = {
        app = var.shopping_deployment_name
      }
    }

    template {
      metadata {
        labels = {
          app                           = var.shopping_deployment_name
          "azure.workload.identity/use" = "true"
        }
      }

      spec {
        service_account_name = kubernetes_service_account_v1.shopping_app.metadata[0].name

        # Keep Shopping Pods together and away from Food Pods.
        affinity {
          pod_affinity {
            required_during_scheduling_ignored_during_execution {
              label_selector {
                match_labels = {
                  app = var.shopping_deployment_name
                }
              }

              topology_key = "kubernetes.io/hostname"
            }
          }

          pod_anti_affinity {
            required_during_scheduling_ignored_during_execution {
              label_selector {
                match_labels = {
                  app = var.app_deployment_name
                }
              }

              topology_key = "kubernetes.io/hostname"
            }
          }
        }

        container {
          name  = var.shopping_container_name
          image = var.shopping_container_image

          port {
            container_port = var.shopping_container_port
          }

          # Shopping Key Vault secrets
          volume_mount {
            name       = "shopping-keyvault-secrets"
            mount_path = "/mnt/secrets-store"
            read_only  = true
          }

          # Shopping persistent data
          volume_mount {
            name       = "shopping-data"
            mount_path = "/app/data"
          }
        }

        # Key Vault CSI volume
        volume {
          name = "shopping-keyvault-secrets"

          csi {
            driver    = "secrets-store.csi.k8s.io"
            read_only = true

            volume_attributes = {
              secretProviderClass =  kubernetes_manifest.shopping_app_keyvault.manifest.metadata.name
            }
          }
        }

        # Shopping PVC
        volume {
          name = "shopping-data"

          persistent_volume_claim {
            claim_name = var.shopping_pvc_name
          }
        }
      }
    }
  }

  depends_on = [
    kubernetes_service_account_v1.shopping_app,
    kubernetes_manifest.shopping_app_keyvault,
    kubernetes_persistent_volume_claim.shopping_app
  ]
}


resource "azurerm_user_assigned_identity" "app" {
  name                = var.app_identity_name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
}

resource "kubernetes_service_account_v1" "secure_app" {
  metadata {
    name      = var.app_service_account_name
    namespace = kubernetes_namespace_v1.secure_app.metadata[0].name

    annotations = {
      "azure.workload.identity/client-id" = azurerm_user_assigned_identity.app.client_id
    }
  }
}

resource "azurerm_federated_identity_credential" "app" {
  name                      = var.app_federated_credential_name
  user_assigned_identity_id = azurerm_user_assigned_identity.app.id

  issuer = azurerm_kubernetes_cluster.aks.oidc_issuer_url

  subject = "system:serviceaccount:${var.app_namespace_name}:${var.app_service_account_name}"

  audience = [
    "api://AzureADTokenExchange"
  ]
}


resource "azurerm_role_assignment" "app_key_vault_secrets_user" {
  scope                = "${azurerm_key_vault.data.id}/secrets/${azurerm_key_vault_secret.database_password.name}"
  role_definition_name = var.app_key_vault_role_name
  principal_id         = azurerm_user_assigned_identity.app.principal_id
}


resource "kubernetes_manifest" "secure_app_keyvault" {
  manifest = {
    apiVersion = "secrets-store.csi.x-k8s.io/v1"
    kind       = "SecretProviderClass"

    metadata = {
      name      = "secure-app-keyvault"
      namespace = kubernetes_namespace_v1.secure_app.metadata[0].name
    }

    spec = {
      provider = "azure"

      parameters = {
        usePodIdentity = "false"

        clientID     = azurerm_user_assigned_identity.app.client_id
        keyvaultName = azurerm_key_vault.data.name
        tenantId     = data.azurerm_client_config.current.tenant_id

        objects = <<-EOT
          array:
            - |
              objectName: ${azurerm_key_vault_secret.database_password.name}
              objectType: secret
        EOT
      }
    }
  }

  depends_on = [
    azurerm_role_assignment.app_key_vault_secrets_user,
    azurerm_private_endpoint.key_vault,

  ]
}

resource "kubernetes_manifest" "shopping_app_keyvault" {
  manifest = {
    apiVersion = "secrets-store.csi.x-k8s.io/v1"
    kind       = "SecretProviderClass"

    metadata = {
      name      = "shopping-app-keyvault"
      namespace = kubernetes_namespace_v1.secure_app.metadata[0].name
    }

    spec = {
      provider = "azure"

      parameters = {
        usePodIdentity = "false"

        clientID     = azurerm_user_assigned_identity.shopping.client_id
        keyvaultName = azurerm_key_vault.data.name
        tenantId     = data.azurerm_client_config.current.tenant_id

        objects = <<-EOT
          array:
            - |
              objectName: ${azurerm_key_vault_secret.shopping_database_password.name}
              objectType: secret
        EOT
      }
    }
  }

  depends_on = [
    azurerm_role_assignment.shopping_key_vault_secrets_user
  ]
}

resource "azurerm_managed_disk" "app_data" {
  name                 = var.app_disk_name
  location             = azurerm_resource_group.main.location
  resource_group_name  = azurerm_resource_group.main.name
  storage_account_type = var.app_disk_storage_account_type
  create_option        = "Empty"
  disk_size_gb         = var.app_disk_size_gb
}

resource "azurerm_managed_disk" "shopping_app" {
  name                 = var.shopping_disk_name
  location             = azurerm_resource_group.main.location
  resource_group_name  = azurerm_resource_group.main.name
  storage_account_type = var.shopping_disk_storage_account_type
  create_option        = "Empty"
  disk_size_gb         = var.shopping_disk_size_gb
}

resource "azurerm_role_assignment" "aks_app_disk" {
  scope                = azurerm_managed_disk.app_data.id
  role_definition_name = "Contributor"
  principal_id         = azurerm_user_assigned_identity.aks.principal_id
}

resource "azurerm_role_assignment" "aks_shopping_disk" {
  scope                = azurerm_managed_disk.shopping_app.id
  role_definition_name = "Contributor"
  principal_id         = azurerm_user_assigned_identity.aks.principal_id
}



resource "kubernetes_persistent_volume" "app_data" {
  metadata {
    name = var.app_pv_name
  }

  spec {
    capacity = {
      storage = var.app_storage_capacity
    }

    access_modes                     = var.app_pv_access_modes
    persistent_volume_reclaim_policy = var.app_pv_reclaim_policy
    storage_class_name               = var.app_pv_storage_class

    persistent_volume_source {
      csi {
        driver        = "disk.csi.azure.com"
        volume_handle = azurerm_managed_disk.app_data.id
        fs_type       = "ext4"

        volume_attributes = {
          cachingMode = "ReadOnly"
        }
      }
    }
  }
}


resource "kubernetes_persistent_volume_claim" "app_data" {
  metadata {
    name      = var.app_pvc_name
    namespace = kubernetes_namespace_v1.secure_app.metadata[0].name
  }

  spec {
    access_modes       = var.app_pvc_access_modes
    storage_class_name = var.app_pv_storage_class
    volume_name        = kubernetes_persistent_volume.app_data.metadata[0].name

    resources {
      requests = {
        storage = var.app_storage_capacity
      }
    }
  }
}

resource "kubernetes_persistent_volume" "shopping_app" {
  metadata {
    name = var.shopping_pv_name
  }

  spec {
    capacity = {
      storage = var.shopping_storage_capacity
    }

    access_modes                     = var.shopping_pv_access_modes
    persistent_volume_reclaim_policy = var.app_pv_reclaim_policy
    storage_class_name               = var.app_pv_storage_class

    persistent_volume_source {
      csi {
        driver        = "disk.csi.azure.com"
        volume_handle = azurerm_managed_disk.shopping_app.id
        fs_type       = "ext4"

        volume_attributes = {
          cachingMode = "ReadOnly"
        }
      }
    }
  }
}


resource "kubernetes_persistent_volume_claim" "shopping_app" {
  metadata {
    name      = var.shopping_pvc_name
    namespace = kubernetes_namespace_v1.secure_app.metadata[0].name
  }

  spec {
    access_modes       = var.shopping_pvc_access_modes
    storage_class_name = var.app_pv_storage_class
    volume_name        = kubernetes_persistent_volume.shopping_app.metadata[0].name

    resources {
      requests = {
        storage = var.shopping_storage_capacity
      }
    }
  }
}


resource "kubernetes_service_v1" "food_app" {
  metadata {
    name      = var.app_service_name
    namespace = kubernetes_namespace_v1.secure_app.metadata[0].name

    labels = {
      app = var.app_deployment_name
    }
  }

  spec {
    selector = {
      app =  var.app_deployment_name
    }

    port {
      port        = var.app_service_port
      target_port = var.app_container_port
    }

    type = "ClusterIP"
  }
}


resource "kubernetes_service_v1" "shopping_app" {
  metadata {
    name      = var.shopping_service_name
    namespace = kubernetes_namespace_v1.secure_app.metadata[0].name

    labels = {
      app = var.shopping_deployment_name
    }
  }

  spec {
    selector = {
      app = var.shopping_deployment_name
    }

    port {
      port        = var.shopping_service_port
      target_port = var.shopping_container_port
    }

    type = "ClusterIP"
  }
}


resource "azurerm_user_assigned_identity" "shopping" {
  name                = var.shopping_identity_name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
}


resource "kubernetes_service_account_v1" "shopping_app" {
  metadata {
    name      = var.shopping_service_account_name
    namespace = kubernetes_namespace_v1.secure_app.metadata[0].name

    annotations = {
      "azure.workload.identity/client-id" = azurerm_user_assigned_identity.shopping.client_id
    }
  }
}

resource "azurerm_federated_identity_credential" "shopping" {
  name                      = var.shopping_federated_credential_name
  user_assigned_identity_id = azurerm_user_assigned_identity.shopping.id

  issuer = azurerm_kubernetes_cluster.aks.oidc_issuer_url

  subject = "system:serviceaccount:${var.app_namespace_name}:${var.shopping_service_account_name}"

  audience = [
    "api://AzureADTokenExchange"
  ]
}

resource "azurerm_role_assignment" "shopping_key_vault_secrets_user" {
  scope                = "${azurerm_key_vault.data.id}/secrets/${azurerm_key_vault_secret.shopping_database_password.name}"
  role_definition_name = var.shopping_key_vault_role_name
  principal_id         = azurerm_user_assigned_identity.shopping.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_public_ip" "application_gateway" {
  name                = var.application_gateway_public_ip_name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  allocation_method = "Static"
  sku               = "Standard"
}

resource "azurerm_web_application_firewall_policy" "main" {
  name                = var.waf_policy_name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  policy_settings {
    enabled = true
    mode    = var.waf_mode

    request_body_check               = true
    max_request_body_size_in_kb      = 128
    request_body_inspect_limit_in_kb = 128
  }

  managed_rules {
    managed_rule_set {
      type    = "OWASP"
      version = var.waf_rule_set_version
    }
  }
}


resource "azurerm_application_gateway" "main" {
  name                = var.application_gateway_name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  sku {
    name = "WAF_v2"
    tier = "WAF_v2"
  }

  autoscale_configuration {
    min_capacity = var.appgw_min_capacity
    max_capacity = var.appgw_max_capacity
  }

  gateway_ip_configuration {
    name      = "appgw-ip-config"
    subnet_id = azurerm_subnet.appgw.id
  }

  frontend_ip_configuration {
    name                 = "appgw-public-frontend"
    public_ip_address_id = azurerm_public_ip.application_gateway.id
  }

  frontend_port {
    name = "appgw-http-port"
    port = 80
  }

  backend_address_pool {
    name = "appgw-backend-pool"
  }

  backend_http_settings {
    name                  = "appgw-backend-http-settings"
    cookie_based_affinity = "Disabled"
    port                  = 80
    protocol              = "Http"
    request_timeout       = 30
  }

  http_listener {
    name                           = "appgw-http-listener"
    frontend_ip_configuration_name = "appgw-public-frontend"
    frontend_port_name             = "appgw-http-port"
    protocol                       = "Http"
  }

  request_routing_rule {
    name                       = "appgw-routing-rule"
    priority                   = 100
    rule_type                  = "Basic"
    http_listener_name         = "appgw-http-listener"
    backend_address_pool_name  = "appgw-backend-pool"
    backend_http_settings_name = "appgw-backend-http-settings"
  }

  firewall_policy_id = azurerm_web_application_firewall_policy.main.id

  lifecycle {
    ignore_changes = [
      backend_address_pool,
      backend_http_settings,
      frontend_port,
      http_listener,
      probe,
      redirect_configuration,
      request_routing_rule,
      rewrite_rule_set,
      ssl_certificate,
      url_path_map,
    ]
  }
}





resource "azurerm_public_ip" "firewall" {
  name                = var.azure_firewall_public_ip_name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  allocation_method = "Static"
  sku               = "Standard"
}

resource "azurerm_firewall" "main" {
  name                = var.azure_firewall_name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  sku_name = "AZFW_VNet"
  sku_tier = var.firewall_policy_sku

  firewall_policy_id = azurerm_firewall_policy.main.id

  ip_configuration {
    name                 = "firewall-ip-configuration"
    subnet_id            = azurerm_subnet.firewall.id
    public_ip_address_id = azurerm_public_ip.firewall.id
  }
}

resource "azurerm_route_table" "aks" {
  name                = var.aks_route_table_name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  route {
    name                   = var.aks_firewall_route_name
    address_prefix         = var.aks_firewall_route_prefix
    next_hop_type          = "VirtualAppliance"
    next_hop_in_ip_address = azurerm_firewall.main.ip_configuration[0].private_ip_address
  }
  route {
    name           = "bypass-firewall-for-appgw"
    address_prefix = var.appgw_subnet_prefix
    next_hop_type  = "VnetLocal"
  }
}

resource "azurerm_subnet_route_table_association" "aks" {
  subnet_id      = azurerm_subnet.aks.id
  route_table_id = azurerm_route_table.aks.id
}


resource "kubernetes_ingress_v1" "food_shopping" {
  metadata {
    name      = "food-shopping-ingress"
    namespace = kubernetes_namespace_v1.secure_app.metadata[0].name


  }

  spec {
    ingress_class_name = "azure-application-gateway"
    rule {
      host = var.food_ingress_hostname

      http {
        path {
          path      = "/"
          path_type = "Prefix"

          backend {
            service {
              name = var.app_service_name

              port {
                number = var.app_service_port
              }
            }
          }
        }
      }
    }

    rule {
      host = var.shopping_ingress_hostname

      http {
        path {
          path      = "/"
          path_type = "Prefix"

          backend {
            service {
              name = var.shopping_service_name

              port {
                number = var.shopping_service_port
              }
            }
          }
        }
      }
    }
  }

  depends_on = [
    kubernetes_service_v1.food_app,
    kubernetes_service_v1.shopping_app,
    azurerm_role_assignment.agic_appgw_contributor,
    azurerm_role_assignment.agic_appgw_subnet_network_contributor,
    azurerm_role_assignment.agic_resource_group_reader,
  ]
}


resource "azurerm_role_assignment" "agic_appgw_contributor" {
  scope                = azurerm_application_gateway.main.id
  role_definition_name = "Contributor"

  principal_id = azurerm_kubernetes_cluster.aks.ingress_application_gateway[0].ingress_application_gateway_identity[0].object_id

  principal_type = "ServicePrincipal"
}

resource "azurerm_role_assignment" "agic_appgw_subnet_network_contributor" {
  scope                = azurerm_subnet.appgw.id
  role_definition_name = "Network Contributor"

  principal_id = azurerm_kubernetes_cluster.aks.ingress_application_gateway[0].ingress_application_gateway_identity[0].object_id

  principal_type = "ServicePrincipal"
}

resource "azurerm_role_assignment" "agic_resource_group_reader" {
  scope                = azurerm_resource_group.main.id
  role_definition_name = "Reader"

  principal_id = azurerm_kubernetes_cluster.aks.ingress_application_gateway[0].ingress_application_gateway_identity[0].object_id

  principal_type = "ServicePrincipal"
}


resource "kubernetes_network_policy_v1" "food_ingress" {
  metadata {
    name      = "food-allow-appgw-only"
    namespace = kubernetes_namespace_v1.secure_app.metadata[0].name
  }

  spec {
    pod_selector {
      match_labels = {
        app = var.app_deployment_name
      }
    }

    policy_types = ["Ingress"]

    ingress {
      from {
        ip_block {
          cidr = var.appgw_subnet_prefix
        }
      }
    }
  }
}

resource "kubernetes_network_policy_v1" "shopping_ingress" {
  metadata {
    name      = "shopping-allow-appgw-only"
    namespace = kubernetes_namespace_v1.secure_app.metadata[0].name
  }

  spec {
    pod_selector {
      match_labels = {
        app = var.shopping_deployment_name
      }
    }

    policy_types = ["Ingress"]

    ingress {
      from {
        ip_block {
          cidr = var.appgw_subnet_prefix
        }
      }
    }
  }
}


resource "azurerm_log_analytics_workspace" "main" {
  name                = var.log_analytics_name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
}

# Firewall: kya allow/deny hua
resource "azurerm_monitor_diagnostic_setting" "firewall" {
  name                           = "diag-firewall"
  target_resource_id             = azurerm_firewall.main.id
  log_analytics_workspace_id     = azurerm_log_analytics_workspace.main.id
  log_analytics_destination_type = "Dedicated"

  enabled_log { category_group = "allLogs" }
  enabled_metric { category = "AllMetrics" }
}

# App Gateway + WAF: kaun block hua, kaunsa rule
resource "azurerm_monitor_diagnostic_setting" "appgw" {
  name                       = "diag-appgw"
  target_resource_id         = azurerm_application_gateway.main.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id

  enabled_log { category_group = "allLogs" }
  enabled_metric { category = "AllMetrics" }
}

# Key Vault: kisne kaunsa secret padha (audit)
resource "azurerm_monitor_diagnostic_setting" "key_vault" {
  name                       = "diag-keyvault"
  target_resource_id         = azurerm_key_vault.data.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id

  enabled_log { category_group = "audit" }
  enabled_metric { category = "AllMetrics" }
}

# AKS control plane logs (kube-audit, etc.)
resource "azurerm_monitor_diagnostic_setting" "aks" {
  name                       = "diag-aks"
  target_resource_id         = azurerm_kubernetes_cluster.aks.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id

  enabled_log { category_group = "allLogs" }
  enabled_metric { category = "AllMetrics" }
}


resource "azurerm_firewall_policy" "main" {
  name                = var.firewall_policy_name
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location

  sku                      = var.firewall_policy_sku
  threat_intelligence_mode = var.firewall_threat_intelligence_mode
}

resource "azurerm_firewall_policy_rule_collection_group" "outbound_security" {
  name               = var.firewall_rule_collection_group_name
  firewall_policy_id = azurerm_firewall_policy.main.id
  priority           = var.firewall_rule_collection_group_priority

  network_rule_collection {
    name     = "deny-outbound-demo-traffic"
    priority = 100
    action   = "Deny"

    rule {
      name                  = "deny-documentation-test-ip"
      protocols             = ["Any"]
      source_addresses      = [var.aks_subnet_prefix]
      destination_addresses = [var.firewall_blocked_test_ip]
      destination_ports     = ["*"]
    }

    rule {
      name                  = "deny-direct-smtp"
      protocols             = ["TCP"]
      source_addresses      = [var.aks_subnet_prefix]
      destination_addresses = ["*"]
      destination_ports     = ["25"]
    }
  }

  # NAYA: Azure Monitor ka network rule (service tag)
  network_rule_collection {
    name     = "allow-azure-monitor-network"
    priority = 150
    action   = "Allow"

    rule {
      name                  = "allow-azure-monitor-tag"
      protocols             = ["TCP"]
      source_addresses      = [var.aks_subnet_prefix]
      destination_addresses = ["AzureMonitor"]
      destination_ports     = ["443"]
    }
  }

  application_rule_collection {
    name     = "allow-aks-required-egress"
    priority = 200
    action   = "Allow"

    rule {
      name                  = "allow-aks-platform"
      source_addresses      = [var.aks_subnet_prefix]
      destination_fqdn_tags = ["AzureKubernetesService"]

      protocols {
        type = "Https"
        port = 443
      }
    }

    rule {
      name              = "allow-entra-login"
      source_addresses  = [var.aks_subnet_prefix]
      destination_fqdns = ["login.microsoftonline.com"]

      protocols {
        type = "Https"
        port = 443
      }
    }

    rule {
      name              = "allow-aks-to-keyvault"
      source_addresses  = [var.aks_subnet_prefix]
      destination_fqdns = ["${var.key_vault_name}.vault.azure.net"]

      protocols {
        type = "Https"
        port = 443
      }
    }

    rule {
      name             = "allow-docker-hub"
      source_addresses = [var.aks_subnet_prefix]
      destination_fqdns = [
        "registry-1.docker.io",
        "auth.docker.io",
        "production.cloudflare.docker.com",
      ]

      protocols {
        type = "Https"
        port = 443
      }
    }
  }

  # NAYA: Azure Monitor ke FQDN + management API
  application_rule_collection {
    name     = "allow-azure-monitor-and-management"
    priority = 250
    action   = "Allow"

    rule {
      name             = "allow-azure-monitor"
      source_addresses = [var.aks_subnet_prefix]
      destination_fqdns = [
        "*.ods.opinsights.azure.com",
        "*.oms.opinsights.azure.com",
        "dc.services.visualstudio.com",
        "*.monitoring.azure.com",
        "global.handler.control.monitor.azure.com",
        "*.ingest.monitor.azure.com",
        "${replace(lower(var.location), " ", "")}.handler.control.monitor.azure.com",
      ]

      protocols {
        type = "Https"
        port = 443
      }
    }

    rule {
      name              = "allow-azure-management-api"
      source_addresses  = [var.aks_subnet_prefix]
      destination_fqdns = ["management.azure.com"]

      protocols {
        type = "Https"
        port = 443
      }
    }
  }
}






















