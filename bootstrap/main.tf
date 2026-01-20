# This needs finished to allow creation of new mgmt subscription if required
resource "random_string" "suffix" {
  length  = 8
  upper   = false
  lower   = true
  numeric = true
  special = false # storage accounts don't allow special chars

  keepers = {
    # 100% immutable – only changes if you really want a new storage account etc
    # need this for repeatedly testing terraform
    immutable_id = "testmanagement-tfstate-2025-permanent"
  }
}

data "azurerm_client_config" "current" {}

locals {
  # never reference azurerm_subscription.mgmt when create_subscription = false
  target_subscription_id = var.create_subscription ? azurerm_subscription.mgmt[0].subscription_id : var.existing_subscription_id
  vnet_subnet_ids        = var.public_network_access_enabled ? [] : [azurerm_subnet.private_endpoints.id]
}

# subscription creation (if required)
data "azurerm_billing_mca_account_scope" "bill_scope" {
  provider = azurerm.billing

  billing_account_name = var.billing_account_name
  billing_profile_name = var.billing_profile_name
  invoice_section_name = var.invoice_section_name
}

resource "azurerm_subscription" "mgmt" {
  count    = var.create_subscription ? 1 : 0
  provider = azurerm.billing

  subscription_name = var.subscription_name
  billing_scope_id  = data.azurerm_billing_mca_account_scope.bill_scope.id
}

resource "azurerm_role_assignment" "terraform_sp_owner_on_sub" {
  count                = var.create_subscription ? 1 : 0
  scope                = "/subscriptions/${local.target_subscription_id}"
  role_definition_name = "Owner"
  principal_id         = data.azurerm_client_config.current.object_id
  depends_on           = [azurerm_subscription.mgmt]
}

# Resource group
resource "azurerm_resource_group" "tfstate" {
  name     = "rg-tfstate-${var.project_short_code}"
  location = var.location
  
  tags     = merge(var.default_tags, { project = var.project_name, purpose = "terraform-state" })
}

#########################################
# Fully private state access (CAF / WAF)
#########################################

# Small management VNet + delegated subnet
resource "azurerm_virtual_network" "this" {
  name                = "vnet-mgmt-${var.project_short_code}"
  location            = var.location
  resource_group_name = azurerm_resource_group.tfstate.name
  address_space       = ["10.0.0.0/16"]

  tags = merge(var.default_tags, { project = var.project_name })
}

resource "azurerm_subnet" "private_endpoints" {
  name                 = "snet-private-endpoints"
  resource_group_name  = azurerm_resource_group.tfstate.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = ["10.0.0.0/24"]
  service_endpoints    = ["Microsoft.Storage"]

  # No delegation for Storage private endpoints – just disable policies
  private_endpoint_network_policies             = "Disabled"
  private_link_service_network_policies_enabled = false
}

# Private DNS zone
resource "azurerm_private_dns_zone" "dns_zone" {
  name                = "privatelink.blob.core.windows.net"
  resource_group_name = azurerm_resource_group.tfstate.name
  tags                = merge(var.default_tags, { project = var.project_name })
}

resource "azurerm_private_dns_zone_virtual_network_link" "blob" {
  name                  = "link-mgmt99-vnet"
  resource_group_name   = azurerm_resource_group.tfstate.name
  private_dns_zone_name = azurerm_private_dns_zone.dns_zone.name
  virtual_network_id    = azurerm_virtual_network.this.id
}

# Private endpoint for the storage account
resource "azurerm_private_endpoint" "endpoint" {
  name                = "pe-tfstate-blob-${var.project_short_code}"
  location            = var.location
  resource_group_name = azurerm_resource_group.tfstate.name
  subnet_id           = azurerm_subnet.private_endpoints.id

  private_service_connection {
    name                           = "psc-tfstate-blob"
    private_connection_resource_id = azurerm_storage_account.tfstate.id
    subresource_names              = ["blob"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [azurerm_private_dns_zone.dns_zone.id]
  }

  tags = merge(var.default_tags, { project = var.project_name })
}

# Key Vault (holds the CMK for storage + future secrets)
resource "azurerm_key_vault" "tfstate" {
  name                        = lower("kv${var.project_short_code}${random_string.suffix.result}")
  location                    = var.location
  resource_group_name         = azurerm_resource_group.tfstate.name
  tenant_id                   = data.azurerm_client_config.current.tenant_id
  sku_name                    = var.keyvault_sku
  purge_protection_enabled    = true               # MUST be true for CMK with Storage
  soft_delete_retention_days  = 90
  enabled_for_disk_encryption = true
  enable_rbac_authorization   = true
  tags                        = merge(var.default_tags, { project = var.project_name, purpose = "terraform-state" })
}

resource "azurerm_role_assignment" "kv_secrets_officer" {
  scope                = azurerm_key_vault.tfstate.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
  depends_on           = [azurerm_storage_account.tfstate]
}

resource "azurerm_role_assignment" "storage_cmk_access" {
  scope                = azurerm_key_vault.tfstate.id
  role_definition_name = "Key Vault Crypto Service Encryption User"
  principal_id         = azurerm_storage_account.tfstate.identity.0.principal_id
  depends_on           = [azurerm_storage_account.tfstate]
}

# Storage Account
resource "azurerm_storage_account" "tfstate" {
  name                            = lower("st${var.project_short_code}${random_string.suffix.result}")
  resource_group_name             = azurerm_resource_group.tfstate.name
  location                        = var.location
  account_tier                    = var.storage_account_tier
  account_replication_type        = var.storage_replication_type
  min_tls_version                 = "TLS1_2"
  shared_access_key_enabled       = false
  public_network_access_enabled   = true
  https_traffic_only_enabled      = true
  account_kind                    = "StorageV2"
  default_to_oauth_authentication = true

  tags = merge(var.default_tags, { project = var.project_name, purpose = "terraform-state" })

  blob_properties {
    versioning_enabled            = true
    change_feed_enabled           = true
    change_feed_retention_in_days = 90
    last_access_time_enabled      = true
    delete_retention_policy {
      days = 90
    }

    container_delete_retention_policy {
      days = 30
    }
  }

  identity {
    type = "SystemAssigned"
  }

  network_rules {
    default_action             = "Deny"
    ip_rules                   = var.local_ip
    virtual_network_subnet_ids = local.vnet_subnet_ids # only private endpoint CAF/WAF
    bypass                     = []
  }
}

# Give the running SP data-plane rights on the tfstate storage account
resource "azurerm_role_assignment" "tfstate_blob_data_owner" {
  scope                = azurerm_storage_account.tfstate.id
  role_definition_name = "Storage Blob Data Owner"
  principal_id         = data.azurerm_client_config.current.object_id # the SP running Terraform

  depends_on = [azurerm_storage_account.tfstate]
}


resource "azurerm_storage_container" "tfstate" {
  name                  = "tfstate"
  storage_account_name  = azurerm_storage_account.tfstate.name
  container_access_type = "private"

  depends_on = [
    azurerm_storage_account.tfstate,
    azurerm_role_assignment.tfstate_blob_data_owner,
    azurerm_private_endpoint.endpoint
  ]
}

resource "azurerm_key_vault_key" "tfstate" {
  name         = "tfstate-cmk"
  key_vault_id = azurerm_key_vault.tfstate.id
  key_type     = "RSA"
  key_size     = 2048

  key_opts = [
    "decrypt",
    "encrypt",
    "sign",
    "unwrapKey",
    "verify",
    "wrapKey",
  ]

  depends_on = [
    azurerm_role_assignment.kv_secrets_officer,
    azurerm_role_assignment.kv_crypto_officer
  ]
}

# Apply CMK to the storage account
resource "azurerm_storage_account_customer_managed_key" "tfstate" {
  storage_account_id = azurerm_storage_account.tfstate.id
  key_vault_id       = azurerm_key_vault.tfstate.id
  key_name           = azurerm_key_vault_key.tfstate.name
  
  depends_on = [
    azurerm_role_assignment.storage_cmk_access
  ]
}

resource "azurerm_role_assignment" "kv_crypto_officer" {
  scope                = azurerm_key_vault.tfstate.id
  role_definition_name = "Key Vault Crypto Officer"
  principal_id         = data.azurerm_client_config.current.object_id
  depends_on           = [azurerm_key_vault.tfstate]
}