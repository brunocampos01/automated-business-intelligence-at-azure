locals {
    # Prefix of every resource and generated runbook, e.g. "product-clientaa"
    name_prefix = "${var.product_name}-${var.client_name_lower}"
}

# Single resource group shared by every module
resource "azurerm_resource_group" "rg" {
    name                        = "${var.product_client_name}-rg"
    location                    = var.location
    tags                        = var.tags
}

module "generate_scripts" {
    source                      = "../scripts"
    python_executable           = var.python_executable
    product_name                = var.product_name
    client_name_lower           = var.client_name_lower
    location                    = var.location
    data_source                 = var.data_source
    email_from                  = var.email_from
    email_to                    = var.email_to
    smtp_server                 = var.smtp_server
    smtp_port                   = var.smtp_port
    column_to_split             = var.column_to_split
    large_volume_table          = var.large_volume_table
    total_month                 = var.total_month
    list_admins                 = var.list_admins
    list_readers                = var.list_readers
}

module "PRODUCT_NAME_storage_account" {
    source                      = "../azure_storage_account"
    product_name                = var.product_name
    client_name_lower           = var.client_name_lower
    location                    = var.location
    resource_group_name         = azurerm_resource_group.rg.name
    sas_rotation_days           = var.sas_rotation_days
    tags                        = var.tags
}

module "PRODUCT_NAME_analysis_services" {
    source                      = "../azure_analysis_services"
    product_name                = var.product_name
    client_name_lower           = var.client_name_lower
    location                    = var.location
    resource_group_name         = azurerm_resource_group.rg.name
    admin_users                 = var.list_admins_global
    allowed_ip_ranges           = var.allowed_ip_ranges
    backup_container_uri        = module.PRODUCT_NAME_storage_account.backup_container_uri
    tags                        = var.tags
}

module "PRODUCT_NAME_automation_account" {
    source                      = "../azure_automation_account"
    name_prefix                 = local.name_prefix
    location                    = var.location
    resource_group_name         = azurerm_resource_group.rg.name
    application_user_login      = var.application_user_login
    application_user_password   = var.application_user_password
    smtp_username               = var.smtp_username
    smtp_password               = var.smtp_password
    tags                        = var.tags

    # The runbooks read files written by generate_scripts
    depends_on                  = [module.generate_scripts]
}

module "PRODUCT_NAME_log_analytics" {
    source                      = "../azure_log_analytics"
    name_prefix                 = local.name_prefix
    location                    = var.location
    resource_group_name         = azurerm_resource_group.rg.name
    retention_in_days           = var.log_retention_days
    analysis_services_id        = module.PRODUCT_NAME_analysis_services.id
    automation_account_id       = module.PRODUCT_NAME_automation_account.id
    tags                        = var.tags
}

#******************************************************************************
# Permissions of the Automation Account managed identity
#******************************************************************************
# Start, stop and read the Analysis Services server
resource "azurerm_role_assignment" "automation_analysis_services" {
    scope                       = module.PRODUCT_NAME_analysis_services.id
    role_definition_name        = "Contributor"
    principal_id                = module.PRODUCT_NAME_automation_account.principal_id
}

# Start the send-email runbook when another runbook fails
resource "azurerm_role_assignment" "automation_operator" {
    scope                       = module.PRODUCT_NAME_automation_account.id
    role_definition_name        = "Automation Operator"
    principal_id                = module.PRODUCT_NAME_automation_account.principal_id
}
