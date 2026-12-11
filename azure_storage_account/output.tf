output "backup_container_uri" {
    description = "Backup container URL with its SAS token, for Analysis Services."
    value       = "${azurerm_storage_account.storage_account.primary_blob_endpoint}${azurerm_storage_container.container_analysis_services.name}${data.azurerm_storage_account_blob_container_sas.account_sas.sas}"
    sensitive   = true
}
