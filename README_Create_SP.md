# Service Principle Creation
You must have a service account with enough permissions for creating subscriptions, key vaults etc
This is an account which should be treated with care.

##############################################################
# UPDATE THESE 4 VALUES BEFORE RUNNING
##############################################################
SP_NAME="tf-mgmt-sp"                     # Any name you like
BILLING_ACCOUNT="1234567"                           # ← Your MCA billing account number (no prefix)
BILLING_PROFILE="ABCD-EFGH-IJKL-MNOP"               # ← Run the helper below if unsure
INVOICE_SECTION="QRST-UVWX-YZ12-3456"               # ← Run the helper below if unsure
MG_ID="root-mg-or-your-mg-id"                       # ← Optional: your target management group, or leave blank ""

##############################################################
# Verify subscription context (critical for RBAC)
##############################################################
az account show --output table

##############################################################
# Create the App Registration (if it doesn't exist)
##############################################################
echo "Creating App Registration..."
if az ad app list --display-name "$SP_NAME" --query "[].appId" -o tsv | grep -q .; then
  echo "App already exists, using existing..."
  APP_ID=$(az ad app list --display-name "$SP_NAME" --query "[].appId" -o tsv)
else
  APP_ID=$(az ad app create \
    --display-name "$SP_NAME" \
    --sign-in-audience AzureADMyOrg \
    --required-resource-accesses @- <<EOF
[
  {
    "resourceAppId": "00000003-0000-0000-c000-000000000000",
    "resourceAccess": [
      {
        "id": "ebfcd32b-bbbd-40ac-a981-7ea3e8166e88",
        "type": "Role"
      },
      {
        "id": "7ab1d382-f21e-4acd-a863-ba3e13f7da61",
        "type": "Role"
      }
    ]
  }
]
EOF
    --query appId -o tsv)
  echo "✓ App created with ID: $APP_ID"
fi

##############################################################
# Create the Service Principal (if it doesn't exist)
##############################################################
echo "Creating Service Principal..."
if az ad sp list --display-name "$SP_NAME" --query "[].id" -o tsv | grep -q .; then
  echo "SP already exists, using existing..."
  SP_OBJECT_ID=$(az ad sp list --display-name "$SP_NAME" --query "[].id" -o tsv)
else
  SP_OBJECT_ID=$(az ad sp create \
    --id "$APP_ID" \
    --query id -o tsv)
  echo "✓ SP created with Object ID: $SP_OBJECT_ID"
fi

##############################################################
# Generate Client Secret (if none exists; expires in 1 year)
##############################################################
echo "Creating Client Secret..."
SCLIENT_SECRET=$(az ad app credential reset \
  --id "$APP_ID" \
  --years 1 \
  --append \
  --query password -o tsv)

echo "Secret created (save it now!): $CLIENT_SECRET"

##############################################################
# Get Tenant ID - remove
##############################################################
TENANT_ID=$(az ad sp show --id "$APP_ID" --query publisherDomain | sed 's/\..*//')  # Or use az account show --query tenantId
echo "✓ Tenant ID: $TENANT_ID"

##############################################################
# Grant admin consent for Graph permissions (already added above)
##############################################################
echo "Granting admin consent for Graph permissions..."
az ad app permission admin-consent --id "$APP_ID"

##############################################################
# Assign subscription creation permission
##############################################################
echo "Assigning 'Owner' on Invoice Section (for subscription creation)..."
az role assignment create \SUBSCRIPTION_ID="$SUBSCRIPTION_ID"
  --assignee "$SP_OBJECT_ID" \
  --role "Owner" \
  --scope "/providers/Microsoft.Billing/billingAccounts/$BILLING_ACCOUNT/billingProfiles/$BILLING_PROFILE/invoiceSections/$INVOICE_SECTION"

##############################################################
# Allow placing new subscriptions into a Management Group
##############################################################
if [[ -n "$MG_ID" && "$MG_ID" != "root-mg-or-your-mg-id" && "$MG_ID" != "" ]]; then
  echo "Assigning Management Group Contributor on $MG_ID..."
  az role assignment create \
    --assignee "$SP_OBJECT_ID" \
    --role "Management Group Contributor" \
    --scope "/providers/Microsoft.Management/managementGroups/$MG_ID"
fi

#  Grant your service principal the Application Administrator role (or Global Administrator if necessary) at the tenant level:
az ad role assignment create \
  --assignee "$SP_OBJECT_ID" \
  --role "Application Administrator" 
  --scope "/"
doesn't work - need to use portal
does the role have been assigned AND activated first??

# for creating an sp you must be a global admin
# Grant the required Graph app permission + admin consent
az ad app permission add \
  --id "$SP_OBJECT_ID" \
  --api 00000003-0000-0000-c000-000000000000 \
  --api-permissions 1bfefb4e-e0b5-418b-a88f-73c46d2cc8e9=Role   # Application.ReadWrite.All

az ad app permission grant \
  --id "$SP_OBJECT_ID" \
  --api 00000003-0000-0000-c000-000000000000 \
  --scope

# don't run this from cloud shell you'll get 
A Cloud Shell credential problem occurred. When you report the issue with the error below, please mention the hostname 'SandboxHost-639000962796106200'
Audience 74612336-14ec-4430-ad9b-26e160ff0fc6 is not a supported MSI token audience.

az ad app permission admin-consent \
  --id "$SP_OBJECT_ID"
# if not creating a subscription
# The Terraform is is interacting with resources at the subscription level (such as creating resources across the subscription), therefore it needs Owner permissions at the subscription level.
az role assignment create \
  --assignee "$SP_OBJECT_ID" \
  --role "Owner" \
  --scope "/subscriptions/$SUBSCRIPTION_ID$"

#grant it the Storage Blob Data Owner role at the storage account level:
az role assignment create \
  --assignee "$SP_OBJECT_ID" \
  --role "Storage Blob Data Owner" \
  --scope /subscriptions/$SUBSCRIPTION_ID/resourceGroups/<resource-group-name>/providers/Microsoft.Storage/storageAccounts/<storage-account-name>

##############################################################
# Done -  note the following down!
##############################################################
echo "  client_id       = \"$APP_ID\""
echo "  client_secret   = \"$CLIENT_SECRET\""
echo "  tenant_id       = \"$TENANT_ID\""
echo "  subscription_id = \"(use your default sub for bootstrap; not needed for sub creation)\""

# Important!!!
# check if your sp has the permissions to create a subscription
# do yourself a favour and do this before testing your terraform since you may see the TooManyRequests error (HTTP 429). This is Azure's rate-limiting mechanism for the Subscription API (Microsoft.Subscription/aliases), triggered by exceeding temporary quotas on creation attempts in your MCA billing profile/invoice section. Multiple failed attempts (e.g., your Terraform hangs + CLI/REST retries) count toward this, even if no subs were created. Throttles reset automatically but can last hours to 24+ hours for subscription endpoints—longer than general ARM APIs.
TEST_ALIAS="test-sub"
az account alias create \
  --name "$TEST_ALIAS" \
  --display-name "Test from CLI" \
  --billing-scope "/providers/Microsoft.Billing/billingAccounts/$BILLING_ACCOUNT/billingProfiles/$BILLING_PROFILE/invoiceSections/$INVOICE_SECTION" \
  --workload Production