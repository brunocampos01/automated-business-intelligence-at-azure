## Module: BI Azure

- Resource group (shared by every module)
- Azure Analysis Services
- Azure Storage Account (backups)
- Azure Automation Account (runbooks, managed identity)
- Azure Log Analytics (with diagnostic settings)
- Generator scripts for runbooks

## Requisites
- Terraform >= 1.5 (providers are pinned in `version.tf` and `.terraform.lock.hcl`)
- Python >= 3.10 (`python_executable` variable; use `python3` on Linux/macOS)
- The Terraform service principal needs `Owner` or `User Access Administrator`, because the configuration creates role assignments for the Automation Account managed identity.

## Upgrading an existing deployment
Earlier versions created the resource group inside each module. It now lives in
`main/main.tf` as `azurerm_resource_group.rg`. Before the first `apply` on an
existing state, move it so Terraform does not plan to destroy it:

```powershell
terraform state list | Select-String azurerm_resource_group
terraform state mv 'module.<MODULE>.azurerm_resource_group.rg' 'azurerm_resource_group.rg'
# then remove the copies left in the other modules from the state (does not delete anything in Azure):
terraform state rm 'module.<OTHER_MODULE>.azurerm_resource_group.rg'
```

Always check that `terraform plan` does not destroy the resource group.
