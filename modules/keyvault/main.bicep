// =============================================================================
// MODULE: Azure Key Vault
// Purpose: Key Vault in RBAC mode with soft-delete and purge protection.
//          Private-endpoint-ready (public access disabled by default in prod).
//
// IMPORTANT DESIGN DECISIONS:
//   - RBAC mode (not access policies) — aligns with Zero Trust and Entra ID
//   - Soft-delete + purge protection enabled by default — cannot be disabled once set
//   - Public network access parameterised so dev can keep it open for convenience
// =============================================================================

@description('Name of the Key Vault (3–24 chars, globally unique)')
param name string

@description('Azure region')
param location string = resourceGroup().location

@description('Entra ID tenant ID for the Key Vault')
param tenantId string = subscription().tenantId

@description('Enable RBAC for data plane access. Recommended: true. Access policies = false (legacy).')
param enableRbacAuthorization bool = true

@description('Soft-delete retention in days (7–90). Cannot be reduced once set.')
@minValue(7)
@maxValue(90)
param softDeleteRetentionInDays int = 90

@description('Prevent permanent deletion even by owners. Set true for prod.')
param enablePurgeProtection bool = true

@description('Allow public internet access to the Key Vault data plane.')
param enablePublicNetworkAccess bool = true
// Set false in prod after deploying Private Endpoint.
// Changing to false before the private endpoint is ready will lock you out.

@description('SKU tier: standard or premium (premium required for HSM-backed keys)')
@allowed(['standard', 'premium'])
param skuName string = 'standard'

@description('Tags to apply to the Key Vault')
param tags object = {}

// -----------------------------------------------------------------------------
// Resource
// -----------------------------------------------------------------------------

resource keyVault 'Microsoft.KeyVault/vaults@2023-07-01' = {
  name: name
  location: location
  tags: tags
  properties: {
    tenantId: tenantId
    sku: {
      family: 'A'
      name: skuName
    }
    enableRbacAuthorization: enableRbacAuthorization
    enableSoftDelete: true               // hardcoded — cannot be disabled
    softDeleteRetentionInDays: softDeleteRetentionInDays
    enablePurgeProtection: enablePurgeProtection ? true : null
    publicNetworkAccess: enablePublicNetworkAccess ? 'Enabled' : 'Disabled'
    networkAcls: enablePublicNetworkAccess ? null : {
      defaultAction: 'Deny'
      bypass: 'AzureServices'            // allow Bicep deployments & Azure Monitor
      ipRules: []
      virtualNetworkRules: []
    }
  }
}

// -----------------------------------------------------------------------------
// Outputs
// -----------------------------------------------------------------------------

@description('Resource ID of the Key Vault')
output keyVaultId string = keyVault.id

@description('Name of the Key Vault')
output keyVaultName string = keyVault.name

@description('URI for accessing secrets/keys (use this in app config)')
output keyVaultUri string = keyVault.properties.vaultUri
