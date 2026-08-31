// ============================================================
// Spoke VNet Module
// Each environment (dev/stage/prod) gets its own spoke VNet.
// Two dedicated Databricks subnets are created (host + container)
// with the required service delegations for VNet injection.
// ============================================================

@description('Azure region.')
param location string

@description('Short environment name used in resource names, e.g. dev | stage | prod.')
param envName string

@description('Spoke VNet address prefix, e.g. 10.1.0.0/16')
param spokeVnetAddressPrefix string

@description('Address prefix for the Databricks host (public) subnet.')
param databricksHostSubnetPrefix string

@description('Address prefix for the Databricks container (private) subnet.')
param databricksContainerSubnetPrefix string

@description('Address prefix for the private-endpoints subnet.')
param privateEndpointSubnetPrefix string

@description('Resource ID of the hub VNet to peer with.')
param hubVnetId string

@description('Tags to apply to all spoke resources.')
param tags object = {}

// ---------------------------------------------------------------------------
// Network Security Groups (required for Databricks VNet injection)
// ---------------------------------------------------------------------------
resource nsgHost 'Microsoft.Network/networkSecurityGroups@2023-05-01' = {
  name: 'nsg-dbw-host-${envName}'
  location: location
  tags: tags
  properties: {}  // Databricks service manages required rules automatically
}

resource nsgContainer 'Microsoft.Network/networkSecurityGroups@2023-05-01' = {
  name: 'nsg-dbw-container-${envName}'
  location: location
  tags: tags
  properties: {}
}

// ---------------------------------------------------------------------------
// Spoke VNet with Databricks subnets and a private-endpoint subnet
// ---------------------------------------------------------------------------
resource spokeVnet 'Microsoft.Network/virtualNetworks@2023-05-01' = {
  name: 'vnet-spoke-${envName}'
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [spokeVnetAddressPrefix]
    }
    subnets: [
      {
        name: 'snet-dbw-host-${envName}'
        properties: {
          addressPrefix: databricksHostSubnetPrefix
          networkSecurityGroup: { id: nsgHost.id }
          delegations: [
            {
              name: 'databricks-delegation'
              properties: {
                serviceName: 'Microsoft.Databricks/workspaces'
              }
            }
          ]
          privateEndpointNetworkPolicies: 'Disabled'
        }
      }
      {
        name: 'snet-dbw-container-${envName}'
        properties: {
          addressPrefix: databricksContainerSubnetPrefix
          networkSecurityGroup: { id: nsgContainer.id }
          delegations: [
            {
              name: 'databricks-delegation'
              properties: {
                serviceName: 'Microsoft.Databricks/workspaces'
              }
            }
          ]
          privateEndpointNetworkPolicies: 'Disabled'
        }
      }
      {
        name: 'snet-private-endpoints-${envName}'
        properties: {
          addressPrefix: privateEndpointSubnetPrefix
          privateEndpointNetworkPolicies: 'Disabled'
        }
      }
    ]
  }
}

// ---------------------------------------------------------------------------
// VNet Peering – spoke → hub
// ---------------------------------------------------------------------------
resource peeringToHub 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2023-05-01' = {
  name: 'peer-${envName}-to-hub'
  parent: spokeVnet
  properties: {
    remoteVirtualNetwork: { id: hubVnetId }
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: true
    allowGatewayTransit: false
    useRemoteGateways: false
  }
}

// ---------------------------------------------------------------------------
// Outputs
// ---------------------------------------------------------------------------
output spokeVnetId string = spokeVnet.id
output spokeVnetName string = spokeVnet.name
output databricksHostSubnetId string = spokeVnet.properties.subnets[0].id
output databricksContainerSubnetId string = spokeVnet.properties.subnets[1].id
output privateEndpointSubnetId string = spokeVnet.properties.subnets[2].id
output nsgHostId string = nsgHost.id
output nsgContainerId string = nsgContainer.id
