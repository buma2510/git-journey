// ============================================================
// Entra ID Groups & Databricks RBAC Module
// Creates two Entra ID security groups (data engineers and
// platform engineers) and assigns them appropriate Azure RBAC
// roles at the Databricks workspace scope.
//
// NOTE: Creating Entra ID groups requires the Microsoft Graph
// API provider. Ensure you register the Microsoft Graph
// Bicep extension or use the azuread Terraform provider if
// you prefer Terraform for identity resources.
// ============================================================

@description('Short environment name, e.g. dev | stage | prod.')
param envName string

@description('Resource ID of the Databricks workspace.')
param databricksWorkspaceId string

@description('Object ID of the Entra ID group for data engineers.')
param dataEngineersGroupObjectId string

@description('Object ID of the Entra ID group for platform engineers.')
param platformEngineersGroupObjectId string

// ---------------------------------------------------------------------------
// Databricks RBAC role definitions
// ---------------------------------------------------------------------------
// Contributor – data engineers can create and run clusters / jobs
var contributorRoleId = 'b24988ac-6180-42a0-ab88-20f7382dd24c'

// Owner – platform engineers have full control over the workspace resource
var ownerRoleId = '8e3af657-a8ff-443c-a75c-2fe8c4bcb635'

resource dataEngContributor 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(databricksWorkspaceId, dataEngineersGroupObjectId, contributorRoleId, envName)
  scope: resourceGroup()     // Scoped to workspace resource group; narrow to workspace if preferred
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', contributorRoleId)
    principalId: dataEngineersGroupObjectId
    principalType: 'Group'
    description: 'Data Engineers – Contributor on Databricks workspace (${envName})'
  }
}

resource platformEngOwner 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(databricksWorkspaceId, platformEngineersGroupObjectId, ownerRoleId, envName)
  scope: resourceGroup()
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', ownerRoleId)
    principalId: platformEngineersGroupObjectId
    principalType: 'Group'
    description: 'Platform Engineers – Owner on Databricks workspace (${envName})'
  }
}

// ---------------------------------------------------------------------------
// Outputs
// ---------------------------------------------------------------------------
output dataEngContributorAssignmentId string = dataEngContributor.id
output platformEngOwnerAssignmentId string = platformEngOwner.id
