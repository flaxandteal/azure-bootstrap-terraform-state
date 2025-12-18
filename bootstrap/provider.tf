# provider.tf

# 1. Provider that authenticates to the *billing* subscription
provider "azurerm" {
  alias = "billing"
  features {}
  storage_use_azuread = true
}

# 2. Provider that will target the *management* subscription
provider "azurerm" {
  features {}
  storage_use_azuread = true

  subscription_id = local.target_subscription_id
}

# azuread provider stays the same
provider "azuread" {
  tenant_id = data.azurerm_client_config.current.tenant_id
}