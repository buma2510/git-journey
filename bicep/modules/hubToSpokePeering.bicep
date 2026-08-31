// ============================================================
// Hub → Spoke Peering Module
// Must be deployed in the hub resource group scope.
// ============================================================

@description('Name of the hub VNet.')
param hubVnetName string

@description('Resource ID of the spoke VNet.')
param spokeVnetId string

@description('Short identifier for the spoke, e.g. dev | stage | prod.')
param spokeLabel string

resource hubToSpokePeering 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2023-05-01' = {
  name: '${hubVnetName}/peer-hub-to-${spokeLabel}'
  properties: {
    remoteVirtualNetwork: { id: spokeVnetId }
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: true
    allowGatewayTransit: false
    useRemoteGateways: false
  }
}

output peeringId string = hubToSpokePeering.id
