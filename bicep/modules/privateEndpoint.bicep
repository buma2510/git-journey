// ============================================================
// Private Endpoints Module
// Creates a private endpoint for one service and registers
// it in the appropriate private DNS zone (centralised in hub).
// Call this module once per service per environment.
// ============================================================

@description('Azure region.')
param location string

@description('Unique name for the private endpoint resource.')
param privateEndpointName string

@description('Resource ID of the target service (storage, key vault, SQL, Databricks, …).')
param serviceResourceId string

@description('Private-link sub-resource (group ID) for the target service.')
@allowed([
  'dfs'         // ADLS Gen2 DFS endpoint
  'blob'        // ADLS Gen2 / Blob
  'vault'       // Key Vault
  'sqlServer'   // Azure SQL
  'databricks_ui_api'  // Databricks workspace
  'browser_authentication' // Databricks browser auth
])
param groupId string

@description('Resource ID of the subnet that will host the private endpoint NIC.')
param subnetId string

@description('Resource ID of the private DNS zone to register the NIC IP into.')
param privateDnsZoneId string

@description('Tags to apply to the private endpoint.')
param tags object = {}

// ---------------------------------------------------------------------------
// Private Endpoint
// ---------------------------------------------------------------------------
resource privateEndpoint 'Microsoft.Network/privateEndpoints@2023-05-01' = {
  name: privateEndpointName
  location: location
  tags: tags
  properties: {
    subnet: { id: subnetId }
    privateLinkServiceConnections: [
      {
        name: '${privateEndpointName}-conn'
        properties: {
          privateLinkServiceId: serviceResourceId
          groupIds: [groupId]
        }
      }
    ]
  }
}

// ---------------------------------------------------------------------------
// DNS Zone Group – auto-registers the PE NIC IP into the private DNS zone
// ---------------------------------------------------------------------------
resource dnsZoneGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2023-05-01' = {
  name: 'default'
  parent: privateEndpoint
  properties: {
    privateDnsZoneConfigs: [
      {
        name: replace(split(privateDnsZoneId, '/')[8], '.', '-')
        properties: {
          privateDnsZoneId: privateDnsZoneId
        }
      }
    ]
  }
}

// ---------------------------------------------------------------------------
// Outputs
// ---------------------------------------------------------------------------
output privateEndpointId string = privateEndpoint.id
output privateEndpointName string = privateEndpoint.name
