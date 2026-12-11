# AGENTS.md

This file provides guidance to AI coding agents (Claude Code, Codex and others) when working with code in this repository.

## Project Overview

This project provisions a complete Azure Business Intelligence infrastructure using Terraform. It creates and configures Azure Analysis Services for OLAP data modeling, backed by Azure Storage (for backups), Azure Automation Account (for scheduled PowerShell runbooks), and Azure Log Analytics. All PowerShell runbooks and TMSL scripts are dynamically generated from a single config file (`set_variables.tfvars`, copied from `set_variables.tfvars.example`) via a Python script.

## Git Workflow

Always work on a feature branch — never commit directly to `main`.

```bash
git checkout -b <type>/<short-description>   # e.g. fix/expired-sas-token
# ... make changes and commit ...
git push -u origin <branch>
gh pr create --title "..." --body "..."
gh pr merge <number> --merge --delete-branch
git checkout main && git reset --hard origin/main
```

`gh` CLI is installed and authenticated (`brunocampos01`). Use it for all PR operations.

## Terraform Commands

Requires Terraform >= 1.5 and Python >= 3.10. All Terraform operations are run from the `main/` directory:

```powershell
Copy-Item set_variables.tfvars.example set_variables.tfvars   # once; git-ignored
cd main
terraform init
terraform validate
terraform plan -var-file="..\set_variables.tfvars" -out plan.out
terraform apply plan.out
terraform destroy -var-file="..\set_variables.tfvars"
```

The Terraform service principal needs `Owner` or `User Access Administrator`, because the configuration creates role assignments for the Automation Account managed identity.

## Tests and CI

```bash
pip install -r requirements-dev.txt
pytest -q tests                                  # generate_scripts.py tests
ruff check --line-length 120 scripts tests
pip install -r requirements-docs.txt
mkdocs build --strict                            # docs into /site
```

The CI pipeline (`.github/workflows/ci.yml`) runs the Python tests, `terraform validate` and `mkdocs build --strict` on every push/PR to `main`.

## Script Generation

`scripts/generate_scripts.py` reads template files and replaces placeholder tags (e.g., `<PRODUCT_NAME>`, `<CLIENT_NAME>`) to produce client-specific scripts. It fails with a clear message (exit code 1) on invalid input, for example when `large_volume_table` has no matching partition file, and before writing anything. Every option can also be set as an environment variable `GENERATE_<OPTION>`; Terraform uses that, because quoting arguments is not portable between `cmd.exe` and `/bin/sh`. It can be run directly for testing:

```bash
python scripts/generate_scripts.py \
  --data_source oracle \   # or postgresql
  --product_name product \
  --client_name clientaa \
  --location brazilsouth \
  --list_admins "user@domain.com" \
  --list_readers "user@domain.com,other@domain.com" \
  --large_volume_table fInfoProcesso \
  --column_to_split id_column_name \
  --total_month 18 \
  --email_from smtp@company.com \
  --email_to admin@company.com \
  --smtp_server email-smtp.us-east-1.amazonaws.com \
  --smtp_port 587
```

Terraform invokes this script via `terraform_data.generate_scripts` in `scripts/scripts.tf`. It runs again when an input, a template or the generator changes, or when a generated file is missing (e.g. after a fresh clone).

## Architecture

### Module Dependency Flow

```
set_variables.tfvars
        │
        ▼
   main/main.tf  (resource group, role assignments, orchestrates all modules)
        │
        ├──► scripts/          → generates PS1 runbooks & TMSL JSON files
        │         ↓ outputs to (git-ignored):
        │    azure_automation_account/runbooks/   (generated *.ps1)
        │    azure_analysis_services/tmsl/        (generated *.json)
        │
        ├──► azure_storage_account/   → outputs backup_container_uri (URL + rotating SAS)
        ├──► azure_analysis_services/ → uses backup_container_uri; outputs id
        ├──► azure_automation_account/ (depends_on scripts) → outputs id, principal_id
        └──► azure_log_analytics/     → workspace + diagnostic settings for AS and Automation
```

### Key Design Decisions

- **One resource group**: created in `main/main.tf` and passed to every module as `resource_group_name`. Modules must not create their own.
- **Script generation before apply**: `module.PRODUCT_NAME_automation_account` has `depends_on = [module.generate_scripts]`, so its `data "local_file"` reads happen after the files are written.
- **Template placeholders**: Source templates live in `scripts/runbooks/` and `scripts/tmsl_mp/` using `PRODUCT_NAME` and `CLIENT_NAME` as literal placeholders. The generator fails if a `<PLACEHOLDER>` is left unreplaced.
- **Authentication in runbooks**: runbooks call `Connect-AzAccount -Identity` (system-assigned managed identity; Run As accounts and AzureRM modules are retired). TMSL commands run as the `application_user` credential; emails use the `smtp_credential` credential.
- **Partition SQL files**: `azure_analysis_services/partitions/*.sql` define Analysis Services table partitions. The `large_volume_table` variable names the one partition that is excluded from daily processing and handled separately.
- **Naming convention**: Azure resource names are `<product_name><client_name_lower>` (no separator; validated as lower-case letters and digits). Automation, Log Analytics and runbook names use the prefix `<product_name>-<client_name_lower>`. The resource group is `<product_client_name>-rg`.
- **Schedules**: `start_time` uses `timeadd(timestamp(), ...)` with `ignore_changes = [start_time]`, so later plans do not recreate them.

### Runbook Scheduling Sequence (Automation Account)

Schedules are set relative to the first `terraform apply` (`azure_automation_account/automation_account.tf`, `local.schedules`):

| Offset | Runbook | Frequency |
|--------|---------|-----------|
| +35m   | Create Analysis Services database | One time |
| +45m   | Start Analysis Services (`action = start`) | Weekdays |
| +55m   | Process daily partitions | Weekdays |
| +65m   | Process large volume table | One time |
| +70m   | Process monthly partitions (resumes and pauses the server itself) | Day 1 of each month |
| +85m   | Backup Analysis Services | Weekdays |
| +95m, +100m | Stop Analysis Services (`action = stop`) | Weekdays |

### Variables Reference (`set_variables.tfvars`)

See `main/variables.tf` for the full list with descriptions.

| Variable | Purpose |
|----------|---------|
| `subscription_id`, `client_id`, `client_secret`, `tenant_id` | Azure service principal credentials |
| `application_user_login` / `application_user_password` | Azure AD user (not the Terraform SP) stored as the `application_user` Automation credential |
| `product_name`, `client_name_lower` | Resource names (lower-case letters and digits) |
| `product_client_name` | Resource group name without `-rg` |
| `data_source` | `oracle` or `postgresql` — selects which TMSL `create_db_*.json` template to use |
| `large_volume_table` | Name of the fact table to partition by month (must match a partition file) |
| `column_to_split` | yyyyMM column used in partition WHERE clause |
| `total_month` | Months kept in Analysis Services |
| `list_admins` / `list_readers` | Comma-separated emails for Analysis Services roles |
| `list_admins_global` | List of admin users set directly on the AS server resource |
| `smtp_*`, `email_*` | Failure email settings; `smtp_username`/`smtp_password` become the `smtp_credential` credential |
| `allowed_ip_ranges` | Public IP ranges allowed through the AS firewall (default: none) |
| `sas_rotation_days` | Backup SAS rotation; apply again before it expires |
