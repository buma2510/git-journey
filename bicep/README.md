# Azure Databricks Platform – Bicep IaC

This repository contains modular Bicep templates that deploy a production-ready
Azure Databricks platform across **three environments** (dev, stage, prod) using
a **hub-spoke network architecture**.

---

## Architecture overview

```
Subscription
├── rg-hub                       Hub VNet + centralised Private DNS Zones
├── rg-databricks-dev            Dev spoke: VNet, Databricks, ADLS, KV, SQL
├── rg-databricks-stage          Stage spoke
├── rg-databricks-prod           Prod spoke
└── rg-dbw-managed-{env}         Azure-managed resource group (Databricks)
```

### Network topology

```
Hub VNet (10.0.0.0/16)
├── snet-shared (10.0.0.0/24)
└── Private DNS Zones (centralised)
    ├── privatelink.azuredatabricks.net
    ├── privatelink.dfs.core.windows.net
    ├── privatelink.blob.core.windows.net
    ├── privatelink.vaultcore.azure.net
    └── privatelink.database.windows.net

Spoke VNet – dev (10.1.0.0/16)       stage (10.2.0.0/16)       prod (10.3.0.0/16)
├── snet-dbw-host-{env}  /24          Databricks host subnet (delegated)
├── snet-dbw-container-{env} /24      Databricks container subnet (delegated)
└── snet-private-endpoints-{env} /24  Private Endpoint NICs
```

### Services and private endpoints

| Service | Private-link group | DNS zone |
|---|---|---|
| Databricks UI / API | `databricks_ui_api` | `privatelink.azuredatabricks.net` |
| Databricks browser auth | `browser_authentication` | `privatelink.azuredatabricks.net` |
| ADLS Gen2 (DFS) | `dfs` | `privatelink.dfs.core.windows.net` |
| ADLS Gen2 (Blob) | `blob` | `privatelink.blob.core.windows.net` |
| Key Vault | `vault` | `privatelink.vaultcore.azure.net` |
| Azure SQL | `sqlServer` | `privatelink.database.windows.net` |

---

## Authentication & authorisation

| Layer | Mechanism |
|---|---|
| Azure RBAC (control plane) | Entra ID groups via `Microsoft.Authorization/roleAssignments` |
| Databricks workspace | Premium SKU – Entra ID passthrough; Unity Catalog ready |
| SQL Server | Entra ID-only auth (`azureADOnlyAuthentication: true`) |
| Key Vault | RBAC mode (`enableRbacAuthorization: true`) |
| ADLS Gen2 | Azure AD-based (no storage-account keys needed) |

### Entra ID groups

| Group | Azure RBAC | Databricks | Key Vault | ADLS Gen2 | SQL |
|---|---|---|---|---|---|
| **Data Engineers** (3 members) | Contributor on workspace RG | Workspace User | Secrets User (read secrets) | Blob Data Contributor | Reader (portal) |
| **Platform Engineers** (2 members) | Owner on workspace RG | Workspace Admin | Administrator | Blob Data Reader | SQL DB Contributor |

> **Pre-requisites:** Create the two Entra ID security groups manually (or via
> `az ad group create`) and paste their object IDs into the `.bicepparam` files
> before deploying.

---

## Repository structure

```
bicep/
├── main.bicep                        Subscription-scoped orchestration
├── modules/
│   ├── hubVnet.bicep                 Hub VNet + private DNS zones
│   ├── spokeVnet.bicep               Spoke VNet with Databricks subnets
│   ├── hubToSpokePeering.bicep       Hub → spoke VNet peering
│   ├── databricksWorkspace.bicep     Databricks workspace (VNet injection)
│   ├── adlsGen2.bicep                ADLS Gen2 storage account
│   ├── keyVault.bicep                Key Vault
│   ├── sqlDatabase.bicep             Azure SQL logical server + database
│   ├── privateEndpoint.bicep         Generic reusable private endpoint
│   └── entraIdRbac.bicep             Databricks workspace RBAC assignments
└── environments/
    ├── dev.bicepparam
    ├── stage.bicepparam
    └── prod.bicepparam
```

---

## Prerequisites

1. **Azure CLI** ≥ 2.50 with Bicep CLI ≥ 0.22
2. **Permissions:** Owner or Contributor + User Access Administrator at
   subscription scope (needed to create resource groups and role assignments)
3. **Entra ID groups** created and object IDs noted
4. **Resource provider registrations:**
   ```bash
   az provider register --namespace Microsoft.Databricks
   az provider register --namespace Microsoft.Network
   az provider register --namespace Microsoft.Storage
   az provider register --namespace Microsoft.KeyVault
   az provider register --namespace Microsoft.Sql
   ```

---

## Deployment

### Step 1 – Edit parameter file

Open `bicep/environments/<env>.bicepparam` and replace:
- `<data-engineers-group-object-id>` with the real object ID
- `<platform-engineers-group-object-id>` with the real object ID
- Storage account / Key Vault / SQL server names (must be globally unique)

### Step 2 – Deploy

```bash
# From the repo root
az deployment sub create \
  --location eastus \
  --template-file bicep/main.bicep \
  --parameters bicep/environments/dev.bicepparam

# Repeat for stage and prod
az deployment sub create \
  --location eastus \
  --template-file bicep/main.bicep \
  --parameters bicep/environments/stage.bicepparam

az deployment sub create \
  --location eastus \
  --template-file bicep/main.bicep \
  --parameters bicep/environments/prod.bicepparam
```

### Step 3 – Grant SQL database-level permissions

After deployment, connect to each SQL database with an Entra ID admin account
and run:

```sql
-- Grant Data Engineers read/write inside the database
CREATE USER [Data Engineers] FROM EXTERNAL PROVIDER;
ALTER ROLE db_datareader ADD MEMBER [Data Engineers];
ALTER ROLE db_datawriter ADD MEMBER [Data Engineers];

-- Grant Platform Engineers ownership (non-prod) or read-only (prod)
CREATE USER [Platform Engineers] FROM EXTERNAL PROVIDER;
ALTER ROLE db_owner ADD MEMBER [Platform Engineers];     -- non-prod
-- ALTER ROLE db_datareader ADD MEMBER [Platform Engineers]; -- prod
```

---

## Security notes

- All services have `publicNetworkAccess: Disabled` – traffic flows exclusively
  via private endpoints.
- Databricks uses **Secure Cluster Connectivity** (`enableNoPublicIp: true`) so
  cluster nodes have no public IPs.
- SQL Server has `restrictOutboundNetworkAccess: Enabled`.
- Key Vault has `enablePurgeProtection: true` and 90-day soft-delete.
- Storage account has `allowBlobPublicAccess: false` and TLS 1.2 minimum.
