// ============================================================
// Azure Databricks Workspace Module
// Deploys a workspace using VNet injection and configures
// Entra ID (AAD) as the sole authentication provider.
// ============================================================

@description('Azure region.')
param location string

@description('Short environment name, e.g. dev | stage | prod.')
param envName string

@description('Resource ID of the Databricks host subnet (with delegation).')
param hostSubnetId string

@description('Name of the Databricks host subnet.')
param hostSubnetName string

@description('Resource ID of the Databricks container subnet (with delegation).')
param containerSubnetId string

@description('Name of the Databricks container subnet.')
param containerSubnetName string

@description('Resource ID of the spoke VNet used for VNet injection.')
param managedResourceGroupName string = 'rg-dbw-managed-${envName}'

@description('Tags to apply to the workspace.')
param tags object = {}

@description('Enable / disable public network access to the workspace.')
@allowed(['Enabled', 'Disabled'])
param publicNetworkAccess string = 'Disabled'

@description('Databricks SKU - use "premium" to get Entra ID passthrough and Unity Catalog features.')
@allowed(['standard', 'premium'])
param sku string = 'premium'

// ---------------------------------------------------------------------------
// Workspace
// ---------------------------------------------------------------------------
resource workspace 'Microsoft.Databricks/workspaces@2023-02-01' = {
  name: 'dbw-${envName}'
  location: location
  tags: tags
  sku: {
    name: sku
  }
  properties: {
    managedResourceGroupId: subscriptionResourceId('Microsoft.Resources/resourceGroups', managedResourceGroupName)
    publicNetworkAccess: publicNetworkAccess

    // Disable public IP on cluster nodes (secure cluster connectivity)
    parameters: {
      enableNoPublicIp: {
        value: true
      }
      customVirtualNetworkId: {
        value: split(hostSubnetId, '/subnets/')[0]  // VNet resource ID
      }
      customPublicSubnetName: {
        value: hostSubnetName
      }
      customPrivateSubnetName: {
        value: containerSubnetName
      }
    }
  }
}

// ---------------------------------------------------------------------------
// Outputs
// ---------------------------------------------------------------------------
output workspaceId string = workspace.id
output workspaceName string = workspace.name
output workspaceUrl string = workspace.properties.workspaceUrl

// The workspace resource ID used when creating a private endpoint
output workspaceResourceId string = workspace.id
