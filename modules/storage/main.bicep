// =============================================================================
// MODULE: Storage Account
// Purpose: Storage account hardened for enterprise use — HTTPS only, TLS 1.2+,
//          no public blob access, private-endpoint-ready.
// =============================================================================

@description('Name of the storage account (3–24 chars, lowercase, globally unique)')
param name string

@description('Azure region')
param location string = resourceGroup().location

@description('Storage SKU — controls redundancy')
@allowed([
  'Standard_LRS'   // local — dev/test only
  'Standard_ZRS'   // zone-redundant — recommended for prod in regions with AZs
  'Standard_GRS'   // geo-redundant — cross-region DR
  'Standard_GZRS'  // geo+zone — highest redundancy
  'Premium_LRS'    // premium block blobs
])
param skuName string = 'Standard_ZRS'

@description('Storage account kind')
@allowed(['StorageV2', 'BlobStorage', 'FileStorage'])
param kind string = 'StorageV2'

@description('Access tier (hot/cool). Only applies to Blob and StorageV2.')
@allowed(['Hot', 'Cool'])
param accessTier string = 'Hot'

@description('Minimum TLS version allowed for requests to the storage account.')
@allowed(['TLS1_0', 'TLS1_1', 'TLS1_2'])
param minimumTlsVersion string = 'TLS1_2'

@description('Allow or deny public blob container access. Always false in prod.')
param allowBlobPublicAccess bool = false

@description('Allow shared key (account key) access. Set false to enforce Entra ID only.')
param allowSharedKeyAccess bool = true
// Note: setting this to false breaks many Azure services that use connection strings.
// Only disable after verifying all consumers use managed identity.

@description('Enable hierarchical namespace (required for ADLS Gen2 / Databricks).')
param isHnsEnabled bool = false

@description('Enable large file shares (required for >5TB Azure Files shares).')
param largeFileSharesState string = 'Disabled'

@description('Tags to apply to the storage account')
param tags object = {}

// -----------------------------------------------------------------------------
// Resource
// -----------------------------------------------------------------------------

resource storageAccount 'Microsoft.Storage/storageAccounts@2023-01-01' = {
  name: name
  location: location
  tags: tags
  sku: {
    name: skuName
  }
  kind: kind
  properties: {
    accessTier: accessTier
    minimumTlsVersion: minimumTlsVersion
    allowBlobPublicAccess: allowBlobPublicAccess
    allowSharedKeyAccess: allowSharedKeyAccess
    isHnsEnabled: isHnsEnabled
    largeFileSharesState: largeFileSharesState
    supportsHttpsTrafficOnly: true       // hardcoded — no HTTP ever
    networkAcls: {
      defaultAction: 'Allow'             // switch to 'Deny' after adding Private Endpoint
      bypass: 'AzureServices'
    }
    encryption: {
      services: {
        blob: { enabled: true }
        file: { enabled: true }
      }
      keySource: 'Microsoft.Storage'     // platform-managed keys; switch to keySource: 'Microsoft.Keyvault' for CMK
    }
  }
}

// -----------------------------------------------------------------------------
// Outputs
// -----------------------------------------------------------------------------

@description('Resource ID of the storage account')
output storageAccountId string = storageAccount.id

@description('Name of the storage account')
output storageAccountName string = storageAccount.name

@description('Primary blob endpoint URI')
output primaryBlobEndpoint string = storageAccount.properties.primaryEndpoints.blob

@description('Primary file endpoint URI')
output primaryFileEndpoint string = storageAccount.properties.primaryEndpoints.file
