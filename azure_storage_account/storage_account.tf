resource "azurerm_storage_account" "storage_account" {
    name                            = "${var.product_name}${var.client_name_lower}"
    resource_group_name             = var.resource_group_name
    location                        = var.location
    account_replication_type        = "RAGRS"
    account_tier                    = "Standard"
    access_tier                     = "Cool"
    account_kind                    = "StorageV2"
    min_tls_version                 = "TLS1_2"
    https_traffic_only_enabled      = true
    allow_nested_items_to_be_public = false
    tags                            = var.tags

    lifecycle {
        precondition {
            condition     = can(regex("^[a-z0-9]{3,24}$", "${var.product_name}${var.client_name_lower}"))
            error_message = "product_name + client_name_lower must be 3-24 lower-case letters and digits (storage account name rules)."
        }
    }
}

#******************************************************************************
# Container
#******************************************************************************
resource "azurerm_storage_container" "container_analysis_services" {
    name                        = "analysis-services-container"
    storage_account_name        = azurerm_storage_account.storage_account.name
    container_access_type       = "private"
}

#******************************************************************************
# SAS token used by Analysis Services to write backups.
# It is rotated every var.sas_rotation_days: the next terraform apply after
# the rotation date issues a new token.
#******************************************************************************
resource "time_rotating" "sas" {
    rotation_days               = var.sas_rotation_days
}

data "azurerm_storage_account_blob_container_sas" "account_sas" {
    connection_string           = azurerm_storage_account.storage_account.primary_connection_string
    container_name              = azurerm_storage_container.container_analysis_services.name
    https_only                  = true

    start                       = time_rotating.sas.rfc3339
    # 30 days of grace after the rotation date
    expiry                      = timeadd(time_rotating.sas.rotation_rfc3339, "720h")

    # delete is needed by Backup-ASDatabase -AllowOverwrite
    permissions {
        read                    = true
        write                   = true
        delete                  = true
        list                    = true
        add                     = false
        create                  = true
    }
}
