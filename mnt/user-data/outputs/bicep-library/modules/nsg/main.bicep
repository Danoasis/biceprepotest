// =============================================================================
// MODULE: Network Security Group
// Purpose: Reusable NSG with parameterised rules. Deploy this first —
//          VNet module references its resource ID.
// =============================================================================

@description('Name of the NSG')
param name string

@description('Azure region')
param location string = resourceGroup().location

@description('Security rules to apply. Empty = default Azure rules only.')
param securityRules array = []
// Each rule object shape:
// {
//   name: 'allow-https'
//   properties: {
//     priority: 100
//     direction: 'Inbound'          // Inbound | Outbound
//     access: 'Allow'               // Allow | Deny
//     protocol: 'Tcp'               // Tcp | Udp | Icmp | *
//     sourceAddressPrefix: '*'      // CIDR, tag (VirtualNetwork), or *
//     sourcePortRange: '*'
//     destinationAddressPrefix: '*'
//     destinationPortRange: '443'
//   }
// }

@description('Tags to apply to the NSG')
param tags object = {}

// -----------------------------------------------------------------------------
// Resource
// -----------------------------------------------------------------------------

resource nsg 'Microsoft.Network/networkSecurityGroups@2023-04-01' = {
  name: name
  location: location
  tags: tags
  properties: {
    securityRules: securityRules
  }
}

// -----------------------------------------------------------------------------
// Outputs — always export id and name so parent templates can reference them
// -----------------------------------------------------------------------------

@description('Resource ID of the NSG — pass this into VNet subnet definitions')
output nsgId string = nsg.id

@description('Name of the NSG')
output nsgName string = nsg.name
