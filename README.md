# Bicep Module Library — Phase 1

Enterprise-grade Azure baseline deployed via reusable Bicep modules.

## Repo structure

```
bicep-library/
├── modules/
│   ├── nsg/main.bicep        # Network Security Group
│   ├── vnet/main.bicep       # Virtual Network + subnets
│   ├── keyvault/main.bicep   # Key Vault (RBAC mode)
│   └── storage/main.bicep    # Storage Account (hardened)
├── parameters/
│   ├── dev.parameters.json
│   └── prod.parameters.json
├── main.bicep                # Orchestrator — calls all modules
└── Deploy-Infrastructure.ps1 # PowerShell wrapper
```

## Deploy

```powershell
# 1. Preview changes (always do this first)
.\Deploy-Infrastructure.ps1 -Environment dev -WhatIf

# 2. Deploy to dev
.\Deploy-Infrastructure.ps1 -Environment dev

# 3. Deploy to prod (prompts for confirmation)
.\Deploy-Infrastructure.ps1 -Environment prod
```

Or with raw Azure CLI:

```bash
az group create --name rg-platform-dev --location eastus

az deployment group create \
  --resource-group rg-platform-dev \
  --template-file main.bicep \
  --parameters @parameters/dev.parameters.json
```

## What gets deployed

| Resource | Dev | Prod |
|---|---|---|
| NSG (app subnet) | HTTPS allow + deny-all | same |
| NSG (mgmt subnet) | Bastion inbound | same |
| VNet | 10.0.0.0/16, 3 subnets | 10.10.0.0/16, 3 subnets |
| Key Vault | RBAC, 7-day soft delete, public ON | RBAC, 90-day soft delete, public OFF |
| Storage | Standard_LRS | Standard_GZRS |

## Key design decisions

**Why RBAC mode on Key Vault, not access policies?**
Access policies are per-vault and don't integrate with Entra ID Conditional Access.
RBAC mode lets you use the same role assignments, PIM, and access reviews as everything
else in Azure. Always use RBAC for new Key Vaults.

**Why `enablePurgeProtection: false` in dev?**
Purge protection is permanent once enabled — you can't turn it off and you can't
reuse the vault name for 90 days after deletion. In dev you want to be able to
tear down and recreate quickly. Never disable it in prod.

**Why `cidrSubnet()` instead of hardcoded subnet ranges?**
`cidrSubnet(vnetAddressPrefix, 24, 0)` calculates the first /24 inside whatever
address space you pass. Change `vnetAddressPrefix` in the parameters file and all
subnet ranges update automatically. No manual CIDR math, no overlap mistakes.

**Why `union()` for NSG attachment on subnets?**
Bicep doesn't allow setting a property to null — if you write
`networkSecurityGroup: null` you get a deployment error. The `union()` pattern
conditionally merges the NSG property only when an `nsgId` is provided, so subnets
like AzureBastionSubnet (which must not have an NSG) work cleanly.

## Next steps (Phase 2)

- Add `modules/policy/` and assign at resource group scope
- Add `modules/privatendpoint/` to lock down Key Vault and Storage in prod
- Wire outputs into the Phase 2 Landing Zone main.bicep
