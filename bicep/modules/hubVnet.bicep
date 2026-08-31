// ============================================================
// Hub VNet Module
// Deploys the central hub VNet and all private DNS zones.
// Private DNS zones are linked to every spoke VNet so that
// private-endpoint DNS resolution works across the topology.
// ============================================================

@description('Azure region for all hub resources.')
param location string

@description('Hub VNet address prefix, e.g. 10.0.0.0/16')
param hubVnetAddressPrefix string = '10.0.0.0/16'

@description('Address prefix for the hub shared-services subnet.')
param hubSubnetPrefix string = '10.0.0.0/24'

@description('Tags to apply to all hub resources.')
param tags object = {}

@description('Array of spoke VNet resource IDs to link DNS zones to.')
param spokeVnetIds array = []

// ---------------------------------------------------------------------------
// Hub Virtual Network
// ---------------------------------------------------------------------------
resource hubVnet 'Microsoft.Network/virtualNetworks@2023-05-01' = {
  name: 'vnet-hub'
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [hubVnetAddressPrefix]
    }
    subnets: [
      {
        name: 'snet-shared'
        properties: {
          addressPrefix: hubSubnetPrefix
          privateEndpointNetworkPolicies: 'Disabled'
        }
      }
    ]
  }
}

// ---------------------------------------------------------------------------
// Private DNS Zones (one per service, centralised in the hub)
// ---------------------------------------------------------------------------
var dnsZoneNames = [
  'privatelink.azuredatabricks.net'           // Databricks browser auth
  'privatelink.dfs.core.windows.net'          // ADLS Gen2
  'privatelink.blob.core.windows.net'         // Blob (fallback / staging)
  'privatelink.vaultcore.azure.net'           // Key Vault
  'privatelink.database.windows.net'          // Azure SQL DB
]

resource privateDnsZones 'Microsoft.Network/privateDnsZones@2020-06-01' = [for zone in dnsZoneNames: {
  name: zone
  location: 'global'
  tags: tags
}]

// Link each DNS zone to the hub VNet
resource hubDnsLinks 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2020-06-01' = [for (zone, i) in dnsZoneNames: {
  name: '${replace(zone, '.', '-')}-hub-link'
  parent: privateDnsZones[i]
  location: 'global'
  tags: tags
  properties: {
    virtualNetwork: { id: hubVnet.id }
    registrationEnabled: false
  }
}]

// Link each DNS zone to every spoke VNet
resource spokeDnsLinks 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2020-06-01' = [for item in flatten([for (zone, zi) in dnsZoneNames: [for (spokeId, si) in spokeVnetIds: { zone: zone, zoneIndex: zi, spokeId: spokeId, spokeIndex: si }]]): {
  name: '${replace(item.zone, '.', '-')}-spoke${item.spokeIndex}-link'
  parent: privateDnsZones[item.zoneIndex]
  location: 'global'
  tags: tags
  properties: {
    virtualNetwork: { id: item.spokeId }
    registrationEnabled: false
  }
}]

// ---------------------------------------------------------------------------
// Outputs
// ---------------------------------------------------------------------------
output hubVnetId string = hubVnet.id
output hubVnetName string = hubVnet.name
output sharedSubnetId string = hubVnet.properties.subnets[0].id

// Map of DNS zone name -> resource ID for use by private-endpoint modules
output privateDnsZoneIds object = reduce(
  map(range(0, length(dnsZoneNames)), i => { key: dnsZoneNames[i], value: privateDnsZones[i].id }),
  {},
  (cur, next) => union(cur, { '${next.key}': next.value })
)
