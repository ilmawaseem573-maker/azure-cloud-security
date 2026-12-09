
variable "subscription_id" {
  description = "Azure subscription ID"
  type        = string
}
variable "location" {
  type    = string
  default = "Central India"
}

variable "resource_group_name" {
  type    = string
  default = "cloud-security-rg"
}

variable "hub_vnet_name" {
  type    = string
  default = "hub-vnet"
}

variable "hub_vnet_address_space" {
  type    = list(string)
  default = ["192.168.0.0/22"]
}
variable "app_vnet_name" {
  type    = string
  default = "app-spoke-vnet"
}

variable "app_vnet_address_space" {
  type    = list(string)
  default = ["172.16.0.0/22"]
}

variable "data_vnet_name" {
  type    = string
  default = "data-spoke-vnet"
}

variable "data_vnet_address_space" {
  type    = list(string)
  default = ["192.168.12.0/22"]
}
variable "firewall_subnet_name" {
  type    = string
  default = "AzureFirewallSubnet"
}

variable "firewall_subnet_prefix" {
  type    = string
  default = "192.168.0.0/26"
}
variable "appgw_subnet_name" {
  type    = string
  default = "appgw-subnet"
}

variable "appgw_subnet_prefix" {
  type    = string
  default = "172.16.0.0/24"
}

variable "aks_subnet_name" {
  type    = string
  default = "aks-subnet"
}

variable "aks_subnet_prefix" {
  type    = string
  default = "172.16.0.64/26"
}
variable "private_endpoint_subnet_name" {
  type    = string
  default = "private-endpoints-subnet"
}

variable "private_endpoint_subnet_prefix" {
  type    = string
  default = "192.168.12.0/26"
}
variable "hub_app_peering_name" {
  type    = string
  default = "hub-to-app-peering"
}

variable "app_hub_peering_name" {
  type    = string
  default = "app-to-hub-peering"
}

variable "hub_data_peering_name" {
  type    = string
  default = "hub-to-data-peering"
}

variable "data_hub_peering_name" {
  type    = string
  default = "data-to-hub-peering"
}

variable "aks_name" {
  type    = string
  default = "secure-aks"
}

variable "aks_dns_prefix" {
  type    = string
  default = "secure-aks-dns"
}

variable "aks_node_count" {
  type    = number
  default = 2
}

variable "aks_vm_size" {
  type    = string
  default = "Standard_D2s_v5"
}

variable "aks_pod_cidr" {
  type    = string
  default = "10.244.0.0/16"
}

variable "aks_service_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "aks_dns_service_ip" {
  type    = string
  default = "10.0.0.10"
}
variable "aks_private_dns_zone_name" {
  type    = string
  default = "privatelink.centralindia.azmk8s.io"
}

variable "aks_private_dns_link_name" {
  type    = string
  default = "aks-private-dns-link"
}

variable "aks_identity_name" {
  type    = string
  default = "secure-aks-identity"
}

variable "aks_dns_role_name" {
  type    = string
  default = "Private DNS Zone Contributor"
}
variable "key_vault_name" {
  type    = string
  default = "ilma-secure-kv-2026"
}

variable "key_vault_sku" {
  type    = string
  default = "standard"
}

variable "key_vault_enabled_for_deployment" {
  type    = bool
  default = false
}

variable "database_secret_name" {
  type    = string
  default = "database-password"
}

variable "database_secret_value" {
  type      = string
  sensitive = true
  default   = "Demo-Only-Pass-2026!"
}

variable "shopping_secret_name" {
  type    = string
  default = "shopping-database-password"
}

variable "shopping_secret_value" {
  type      = string
  sensitive = true
  default   = "nakli-shopping-password"
}

variable "key_vault_secrets_role_name" {
  type    = string
  default = "Key Vault Secrets officer"
}

variable "key_vault_private_endpoint_name" {
  type    = string
  default = "key-vault-private-endpoint"
}

variable "key_vault_private_connection_name" {
  type    = string
  default = "key-vault-private-connection"
}

variable "key_vault_private_service_name" {
  type    = string
  default = "vault"
}


variable "key_vault_private_dns_zone_name" {
  type    = string
  default = "privatelink.vaultcore.azure.net"
}


variable "key_vault_private_dns_zone_group_name" {
  type    = string
  default = "key-vault-dns-zone-group"
}


variable "key_vault_private_dns_link_name" {
  type    = string
  default = "key-vault-app-spoke-dns-link"
}



variable "app_namespace_name" {
  type    = string
  default = "secure-app-ns"
}


variable "app_deployment_name" {
  type    = string
  default = "food-app"
}

variable "app_container_name" {
  type    = string
  default = "food-app-container"
}

variable "app_container_image" {
  type    = string
  default = "kodekloud/ecommerce:food"
}

variable "app_replica_count" {
  type    = number
  default = 3
}

variable "app_container_port" {
  type    = number
  default = 8080
}

variable "shopping_deployment_name" {
  type    = string
  default = "shopping-app"
}

variable "shopping_container_name" {
  type    = string
  default = "shopping-app-container"
}

variable "shopping_container_image" {
  type    = string
  default = "kodekloud/ecommerce:apparels"
}

variable "shopping_replica_count" {
  type    = number
  default = 3
}

variable "shopping_container_port" {
  type    = number
  default = 8080
}



variable "app_identity_name" {
  type    = string
  default = "secure-app-identity"
}
variable "app_service_account_name" {
  type    = string
  default = "secure-app-sa"
}


variable "app_federated_credential_name" {
  type    = string
  default = "secure-app-federated-credential"
}

variable "app_key_vault_role_name" {
  type    = string
  default = "Key Vault Secrets User"
}

variable "app_disk_name" {
  type    = string
  default = "app-data-disk"
}

variable "app_disk_size_gb" {
  type    = number
  default = 10
}

variable "app_disk_storage_account_type" {
  type    = string
  default = "StandardSSD_LRS"
}

variable "shopping_disk_name" {
  type    = string
  default = "shopping-app-data-disk"
}

variable "shopping_disk_size_gb" {
  type    = number
  default = 16
}

variable "shopping_disk_storage_account_type" {
  type    = string
  default = "StandardSSD_LRS"
}












variable "app_pv_name" {
  type    = string
  default = "app-data-pv"
}

variable "app_storage_capacity" {
  type    = string
  default = "10Gi"
}

variable "app_pv_access_modes" {
  type    = list(string)
  default = ["ReadWriteOnce"]
}

variable "app_pv_reclaim_policy" {
  type    = string
  default = "Retain"
}

variable "app_pv_storage_class" {
  type    = string
  default = "managed-csi"
}

variable "app_pvc_name" {
  type    = string
  default = "app-data-pvc"
}

variable "app_pvc_access_modes" {
  type    = list(string)
  default = ["ReadWriteOnce"]
}

variable "shopping_pv_name" {
  type    = string
  default = "shopping-app-pv"
}

variable "shopping_storage_capacity" {
  type    = string
  default = "16Gi"
}


variable "shopping_pv_access_modes" {
  type    = list(string)
  default = ["ReadWriteOnce"]
}

variable "shopping_pvc_name" {
  type    = string
  default = "shopping-app-pvc"
}

variable "shopping_pvc_access_modes" {
  type    = list(string)
  default = ["ReadWriteOnce"]
}

variable "app_service_name" {
  type    = string
  default = "food-app-service"
}

variable "app_service_port" {
  type    = number
  default = 80
}

variable "shopping_service_name" {
  type    = string
  default = "shopping-app-service"
}

variable "shopping_service_port" {
  type    = number
  default = 80
}



variable "shopping_identity_name" {
  type    = string
  default = "shopping-app-identity"
}

variable "shopping_service_account_name" {
  type    = string
  default = "shopping-app-sa"
}
variable "shopping_federated_credential_name" {
  type    = string
  default = "shopping-app-federated-credential"
}


variable "shopping_key_vault_role_name" {
  type    = string
  default = "Key Vault Secrets User"
}

variable "application_gateway_name" {
  type    = string
  default = "secure-app-gateway"
}

variable "application_gateway_public_ip_name" {
  type    = string
  default = "secure-app-gateway-pip"
}

variable "waf_policy_name" {
  type    = string
  default = "secure-app-waf-policy"
}

variable "waf_mode" {
  type    = string
  default = "Prevention"
}

variable "waf_rule_set_version" {
  type    = string
  default = "3.2"
}

variable "appgw_min_capacity" {
  type    = number
  default = 1
}

variable "appgw_max_capacity" {
  type    = number
  default = 2
}


variable "firewall_policy_name" {
  type    = string
  default = "cloud-security-firewall-policy"
}

variable "firewall_policy_sku" {
  type    = string
  default = "Standard"
}

variable "firewall_threat_intelligence_mode" {
  type    = string
  default = "Alert"
}

variable "firewall_rule_collection_group_name" {
  type    = string
  default = "outbound-security-rules"
}

variable "firewall_rule_collection_group_priority" {
  type    = number
  default = 300
}

variable "firewall_blocked_test_ip" {
  type    = string
  default = "203.0.113.10/32"
}


variable "azure_firewall_public_ip_name" {
  type    = string
  default = "cloud-security-firewall-pip"
}

variable "aks_route_table_name" {
  type    = string
  default = "aks-firewall-route-table"
}

variable "aks_firewall_route_name" {
  type    = string
  default = "default-route-to-firewall"
}

variable "aks_firewall_route_prefix" {
  type    = string
  default = "0.0.0.0/0"
}

variable "azure_firewall_name" {
  type    = string
  default = "cloud-security-firewall"
}

variable "food_ingress_hostname" {
  type    = string
  default = "food.example.com"
}

variable "shopping_ingress_hostname" {
  type    = string
  default = "shopping.example.com"
}

variable "log_analytics_name" {
  description = "Name of the Log Analytics workspace"
  type        = string
  default     = "log-secure-aks"
}


