output "id" {
    value = azurerm_automation_account.automation_account.id
}

output "principal_id" {
    description = "Object id of the system-assigned managed identity."
    value       = azurerm_automation_account.automation_account.identity[0].principal_id
}
