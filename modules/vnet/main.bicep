// =============================================================================
// MODULE: Virtual Network
// Purpose: Hub or spoke VNet with configurable subnets. Each subnet accepts
//          an optional NSG ID — pass the output from the NSG module.
// =============================================================================

@description('Name of the Virtual Network')
param name string

@description('Azure region')
param location string = resourceGroup().location

@description('Address space for the VNet (list of CIDR blocks)')
param addressPrefixes array
// Example: ['10.0.0.0/16']

@description('Subnets to create inside this VNet')
param subnets array = []
// Each subnet object shape:
// {
//   name: 'snet-app'
//   addressPrefix: '10.0.1.0/24'
//   nsgId: '/subscriptions/.../resourceGroups/.../providers/Microsoft.Network/networkSecurityGroups/nsg-app'
//   // nsgId is optional — omit the nsg property entirely if not needed
//   serviceEndpoints: []          // optional: e.g. ['Microsoft.Storage']
//   privateEndpointNetworkPolicies: 'Disabled'  // required for Private Endpoints
// }

@description('Custom DNS servers. Empty = use Azure default DNS.')
param dnsServers array = []

@description('Tags to apply to the VNet')
param tags object = {}

// -----------------------------------------------------------------------------
// Build the subnet array dynamically.
// We use a conditional expression to attach the NSG only when nsgId is provided.
// This avoids the Bicep error of setting nsg to null.
// -----------------------------------------------------------------------------

var subnetsWithNsg = [for subnet in subnets: {
  name: subnet.name
  properties: union(
    {
      addressPrefix: subnet.addressPrefix
      privateEndpointNetworkPolicies: contains(subnet, 'privateEndpointNetworkPolicies')
        ? subnet.?privateEndpointNetworkPolicies ?? 'Enabled'
        : 'Enabled'
      serviceEndpoints: contains(subnet, 'serviceEndpoints')
        ? map(subnet.?serviceEndpoints ?? [], ep => { service: ep })
        : []
    },
    // Only add the nsg property when nsgId is provided
    contains(subnet, 'nsgId') && !empty(subnet.nsgId)
      ? { networkSecurityGroup: { id: subnet.nsgId } }
      : {}
  )
}]

// -----------------------------------------------------------------------------
// Resource
// -----------------------------------------------------------------------------

resource vnet 'Microsoft.Network/virtualNetworks@2023-04-01' = {
  name: name
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: addressPrefixes
    }
    dhcpOptions: !empty(dnsServers) ? { dnsServers: dnsServers } : null
    subnets: subnetsWithNsg
  }
}

// -----------------------------------------------------------------------------
// Outputs
// -----------------------------------------------------------------------------

@description('Resource ID of the VNet')
output vnetId string = vnet.id

@description('Name of the VNet')
output vnetName string = vnet.name

@description('Array of objects: { name, id } for each subnet — use this to look up subnet IDs')
output subnets array = [for (subnet, i) in subnets: {
  name: vnet.properties.subnets[i].name
  id: vnet.properties.subnets[i].id
}]
