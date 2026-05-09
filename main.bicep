// =============================================================================
// MAIN: Azure Enterprise Platform — Phase 1 baseline
// Deploys: NSG → VNet → Key Vault → Storage Account
//
// Deploy:
//   az deployment group create \
//     --resource-group rg-platform-dev \
//     --template-file main.bicep \
//     --parameters @parameters/dev.parameters.json
// =============================================================================

targetScope = 'resourceGroup'

// -----------------------------------------------------------------------------
// Parameters — values come from environment-specific parameters files
// -----------------------------------------------------------------------------

@description('Short environment name used in resource naming (dev | staging | prod)')
@allowed(['dev', 'staging', 'prod'])
param environment string

@description('Azure region for all resources')
param location string = resourceGroup().location

@description('Project or workload name — used in resource naming')
param projectName string

@description('VNet address space')
param vnetAddressPrefix string = '10.0.0.0/16'

@description('Tags applied to all resources')
param tags object = {}

// -----------------------------------------------------------------------------
// Variables — naming convention: <type>-<project>-<env>
// Centralise naming here so all modules stay consistent.
// -----------------------------------------------------------------------------

var baseName = '${projectName}-${environment}'
var nsgAppName = 'nsg-app-${baseName}'
var nsgMgmtName = 'nsg-mgmt-${baseName}'
var vnetName = 'vnet-${baseName}'
var kvName = 'kv-${baseName}'          // must be ≤24 chars globally unique
var storageName = replace('st${projectName}${environment}', '-', '')  // storage names: no hyphens

var commonTags = union(tags, {
  environment: environment
  project: projectName
  managedBy: 'bicep'
})

// -----------------------------------------------------------------------------
// 1. NSG — app subnet rules
//    Deploy NSGs before VNet so IDs are available for subnet definitions
// -----------------------------------------------------------------------------

module nsgApp 'modules/nsg/main.bicep' = {
  name: 'deploy-nsg-app'
  params: {
    name: nsgAppName
    location: location
    tags: commonTags
    securityRules: [
      // Allow HTTPS inbound from the internet (or restrict to specific CIDR in prod)
      {
        name: 'allow-https-inbound'
        properties: {
          priority: 100
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: '*'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '443'
          description: 'Allow HTTPS from internet'
        }
      }
      // Deny all other inbound — explicit deny is best practice
      {
        name: 'deny-all-inbound'
        properties: {
          priority: 4096
          direction: 'Inbound'
          access: 'Deny'
          protocol: '*'
          sourceAddressPrefix: '*'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '*'
          description: 'Explicit deny-all — block anything not matched above'
        }
      }
    ]
  }
}

// -----------------------------------------------------------------------------
// 2. NSG — management / bastion subnet
// -----------------------------------------------------------------------------

module nsgMgmt 'modules/nsg/main.bicep' = {
  name: 'deploy-nsg-mgmt'
  params: {
    name: nsgMgmtName
    location: location
    tags: commonTags
    securityRules: [
      // Azure Bastion requires port 443 from GatewayManager service tag
      {
        name: 'allow-bastion-inbound'
        properties: {
          priority: 100
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: 'GatewayManager'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '443'
          description: 'Required for Azure Bastion control plane'
        }
      }
    ]
  }
}

// -----------------------------------------------------------------------------
// 3. VNet — references NSG IDs from step 1 and 2
// -----------------------------------------------------------------------------

module vnet 'modules/vnet/main.bicep' = {
  name: 'deploy-vnet'
  params: {
    name: vnetName
    location: location
    tags: commonTags
    addressPrefixes: [vnetAddressPrefix]
    subnets: [
      {
        name: 'snet-app'
        addressPrefix: cidrSubnet(vnetAddressPrefix, 24, 0)  // 10.0.0.0/24
        nsgId: nsgApp.outputs.nsgId
        privateEndpointNetworkPolicies: 'Disabled'           // required for Private Endpoints
      }
      {
        name: 'snet-mgmt'
        addressPrefix: cidrSubnet(vnetAddressPrefix, 24, 1)  // 10.0.1.0/24
        nsgId: nsgMgmt.outputs.nsgId
      }
      {
        name: 'AzureBastionSubnet'    // name is fixed — Azure requires exactly this
        addressPrefix: cidrSubnet(vnetAddressPrefix, 26, 8)  // 10.0.2.0/26 (min /26 for Bastion)
        // No NSG on Bastion subnet — Azure manages it
      }
    ]
  }
}

// -----------------------------------------------------------------------------
// 4. Key Vault
// -----------------------------------------------------------------------------

module keyVault 'modules/keyvault/main.bicep' = {
  name: 'deploy-keyvault'
  params: {
    name: kvName
    location: location
    tags: commonTags
    enableRbacAuthorization: true
    softDeleteRetentionInDays: environment == 'prod' ? 90 : 7
    enablePurgeProtection: environment == 'prod' ? true : false
    enablePublicNetworkAccess: environment == 'prod' ? false : true
  }
}

// -----------------------------------------------------------------------------
// 5. Storage Account
// -----------------------------------------------------------------------------

module storage 'modules/storage/main.bicep' = {
  name: 'deploy-storage'
  params: {
    name: storageName
    location: location
    tags: commonTags
    skuName: environment == 'prod' ? 'Standard_GZRS' : 'Standard_LRS'
    allowBlobPublicAccess: false
  }
}

// -----------------------------------------------------------------------------
// Outputs — expose key IDs for downstream modules (Phase 2, 3, etc.)
// -----------------------------------------------------------------------------

output vnetId string = vnet.outputs.vnetId
output vnetName string = vnet.outputs.vnetName
output appSubnetId string = vnet.outputs.subnets[0].id
output keyVaultId string = keyVault.outputs.keyVaultId
output keyVaultUri string = keyVault.outputs.keyVaultUri
output storageAccountId string = storage.outputs.storageAccountId
output storageAccountName string = storage.outputs.storageAccountName
