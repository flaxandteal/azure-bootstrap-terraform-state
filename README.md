# azure-bootstrap-terraform-state
Creates managenment groups, a dedicated management subscription, the storage account + container + Key Vault and service principal.

TODO breakglass account!!!! sji todo

## Management Group Hierarchy
Simple structure with each client (or you could go with project) having a dedicated management group with prod and non-prod rg's below them.
See https://learn.microsoft.com/en-us/azure/architecture/guide/multitenant/approaches/resource-organization#separate-subscriptions-in-separate-microsoft-entra-tenants

Tenant Root
│
├─ mg-platform
│    ├─ Shared resources (logging, monitoring, policy definitions)
│    └─ Optional shared subscriptions
│
├─ mg-clientA
│    ├─ mg-prod
│    │    └─ prod subscriptions for project
│    |    ├─ uat subscription(s)
│    └─ mg-nonprod
│         ├─ dev subscription(s)
│         ├─ stage subscription(s)
│         └─ sandbox subscription(s)
│
└─ mg-clientB
     ├─ mg-prod
     │    └─ prod subscriptions for Project B
     └─ mg-nonprod
          ├─ dev subscription(s)
          ├─ uat subscription(s)
          ├─ stage subscription(s)
          └─ sandbox subscription(s)

# Usage
Create a new project (15 minutes)

## Prerequisites

### Tenant Creation
Tenant must already be created and must attached to a billing account.

# Ensure your tenant has a minimum of two break glass accounts

# Create Service Principle for tenant
 See README_Create_SP.md

Wait for RBAC propagation, amy take a few minutes


### Install and log into Azure as Service Principal
Install Azure CLI if you don't already have it. Then run:
``` 
# Replace these with the values from your script output
SP_OBJECT_ID="your-app-id-here"          # same as appId
CLIENT_SECRET=""      # the long secret you saved
TENANT_ID=""       # the root tenant GUID

# Log in as the service principal (no browser popup)
az login \
  --service-principal \
  --username "$SP_OBJECT_ID" \
  --password "$CLIENT_SECRET" \
  --tenant "$TENANT_ID"

# If you're not using an SP login as your own user
az login \
  --tenant a04744a7-084e-474c-b261-15f8c8b03d47 \
  --use-device-code

# Reset and get a new secret (if you failed to note the correct secret previously)
CLIENT_SECRET=$(az ad app credential reset \
  --id 1ae7967c-1544-443b-a77e-35a70a7bb493 \
  --years 1 \
  --query password -o tsv)

echo "New secret: $NEW_SECRET"

az account show
```

Run the following to check:
``` bash
# List billing accounts
az billing account list
```

```
If it returns nothing then no billing account is attached to the tenant.

You will need the billing information for updating your tfvars. The expected format in the tfvars is: 
/providers/Microsoft.Billing/billingAccounts/<billingAccountId>/billingProfiles/<billingProfileId>/invoiceSections/<invoiceSection>
The easiest way to find this is to simply go to Subscriptions, Add Subscription. The values you need will be displayed there.

Billing Invoice section is also required to create a subscription

## Create Project
1. Clone this project
2. Execute the following (replacing <project> with the name of the project and editing the copied files):
``` bash
cd bootstrap
cp ../terraform.tfvars.example terraform.tfvars #open and edit this file!

terraform fmt
terraform validate
terraform init -upgrade
terraform plan -out=tf.plan
terraform apply
```
Done. Terraform state container is deployed, SP is in Key Vault.

## Design
azure-bootstrap-terraform-state/
├── bootstrap/                  # Terraform that creates the management landing zone + state
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   ├── versions.tf
│   └── provider.tf
│   └── terraform.tfvars.example # Copy, rename and update for project
├── project-template.hcl         # Copy, rename and update for project
├── run.sh                      # One-command script your devs run
├── README.md