// ============================================================
// Azure Key Vault Module
// Creates a Key Vault restricted to private endpoints.
// Entra ID (RBAC) is used for access control instead of
// legacy access policies.
// ============================================================

@description('Azure region.')
param location string

@description('Short environment name, e.g. dev | stage | prod.')
param envName string

@description('Key Vault name must be globally unique, 3-24 chars.')
param keyVaultName string

@description('Tags to apply to the Key Vault.')
param tags object = {}

@description('Object ID of the Entra ID group for data engineers (Key Vault Secrets User).')
param dataEngineersGroupObjectId string

@description('Object ID of the Entra ID group for platform engineers (Key Vault Administrator).')
param platformEngineersGroupObjectId string

@description('Tenant ID used to configure Key Vault.')
param tenantId string = tenant().tenantId

// ---------------------------------------------------------------------------
// Key Vault
// ---------------------------------------------------------------------------
resource keyVault 'Microsoft.KeyVault/vaults@2023-02-01' = {
  name: keyVaultName
  location: location
  tags: tags
  properties: {
    tenantId: tenantId
    sku: {
      family: 'A'
      name: 'standard'
    }
    enableRbacAuthorization: true       // Use Entra ID RBAC, not access policies
    enableSoftDelete: true
    softDeleteRetentionInDays: 90
    enablePurgeProtection: true
    publicNetworkAccess: 'Disabled'      // Private endpoint only
    networkAcls: {
      bypass: 'AzureServices'
      defaultAction: 'Deny'
      ipRules: []
      virtualNetworkRules: []
    }
  }
}

// ---------------------------------------------------------------------------
// RBAC – Entra ID groups
// ---------------------------------------------------------------------------
// Key Vault Secrets User – data engineers can read secrets at runtime
var kvSecretsUserRoleId = '4633458b-17de-408a-b874-0445c86b69e6'
resource dataEngSecretsUserAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(keyVault.id, dataEngineersGroupObjectId, kvSecretsUserRoleId)
  scope: keyVault
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', kvSecretsUserRoleId)
    principalId: dataEngineersGroupObjectId
    principalType: 'Group'
  }
}

// Key Vault Administrator – platform engineers manage secrets, keys, certificates
var kvAdminRoleId = '00482a5a-887f-4fb3-b363-3b7fe8e74483'
resource platformEngAdminAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(keyVault.id, platformEngineersGroupObjectId, kvAdminRoleId)
  scope: keyVault
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', kvAdminRoleId)
    principalId: platformEngineersGroupObjectId
    principalType: 'Group'
  }
}

// ---------------------------------------------------------------------------
// Outputs
// ---------------------------------------------------------------------------
output keyVaultId string = keyVault.id
output keyVaultName string = keyVault.name
output keyVaultUri string = keyVault.properties.vaultUri
