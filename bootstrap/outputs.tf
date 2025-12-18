output "current_user" {
  value = data.azurerm_client_config.current.object_id
}

output "project_name" {
  value = var.project_name
}

output "project_short_code" {
  value = var.project_short_code
}

output "subscription_id" {
  value = var.create_subscription ? azurerm_subscription.mgmt[0].subscription_id : null
}

output "storage_account_name" {
  value = azurerm_storage_account.tfstate.name
}

output "storage_container_name" {
  value = azurerm_storage_container.tfstate.name
}

output "resource_group_name" {
  value = azurerm_resource_group.tfstate.name
}

output "key_vault_name" {
  value = azurerm_key_vault.tfstate.name
}

output "backend_config" {
  description = "AzureRM backend configuration values"
  value = {
    resource_group_name  = azurerm_resource_group.tfstate.name
    storage_account_name = azurerm_storage_account.tfstate.name
    container_name       = azurerm_storage_container.tfstate.name
    key                  = "platform.tfstate"
  }
}
