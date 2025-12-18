# Required – must be set per project
variable "project_name" {
  type        = string
  description = "Full project name (e.g. Bootstrap Migration 2025)"
}

variable "project_short_code" {
  type        = string
  description = "3-5 letter unique, < 24 chars"
}

variable "create_subscription" {
  type        = bool
  default     = true
  description = "Set to false if you want to reuse an existing subscription"
}

variable "existing_subscription_id" {
  description = "Subscription ID of the pre-existing subscription (required when create_subscription = false)"
  type        = string
  default     = "" # leave empty if you're letting Terraform create it
}

variable "billing_account_name" {
  type        = string
  default     = null
  description = "Billing account name (EA enrollment account or MCA billing account)"
}

variable "billing_profile_name" {
  type        = string
  default     = null
  description = "Billing profile name (EA enrollment account or MCA billing account)"
}

variable "invoice_section_name" {
  type        = string
  default     = null
  description = "invoice Section name (EA enrollment account or MCA billing account)"
}

variable "location" {
  type        = string
  description = "Azure region for all management resources"
}

variable "subscription_name" {
  type        = string
  default     = ""
  description = "Name for the management subscription"
}

variable "public_network_access_enabled" {
  type        = bool
  default     = false
  description = "Set to true during testing only"
}

variable "local_ip" {
  type        = list(string)
  default     = []
  description = "Set to your own ip for testing"
}

# Configurable defaults
variable "purge_protection_enabled" {
  type        = bool
  default     = true
  description = "Set to false during testing only"
}

variable "storage_account_tier" {
  type    = string
  default = "Standard"
}

variable "storage_replication_type" {
  type    = string
  default = "LRS"
}

variable "keyvault_sku" {
  type    = string
  default = "standard"
}

variable "create_private_endpoints" {
  type        = bool
  default     = true
  description = "Create private endpoints + tiny management VNet for fully private state"
}

variable "default_tags" {
  type        = map(string)
  default     = {}
  description = "Tags applied to all resources"
}