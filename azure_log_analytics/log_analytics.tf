resource "azurerm_log_analytics_workspace" "log_analytics_workspace" {
    name                          = "${var.name_prefix}-logaw"
    location                      = var.location
    resource_group_name           = var.resource_group_name
    sku                           = "PerGB2018"
    retention_in_days             = var.retention_in_days
    tags                          = var.tags
}

#******************************************************************************
# Diagnostic settings: send logs to the workspace so the queries in
# queries/*.kql (AzureDiagnostics / AzureMetrics) return data
#******************************************************************************
resource "azurerm_monitor_diagnostic_setting" "analysis_services" {
    name                          = "send-to-log-analytics"
    target_resource_id            = var.analysis_services_id
    log_analytics_workspace_id    = azurerm_log_analytics_workspace.log_analytics_workspace.id

    enabled_log {
        category                  = "Engine"
    }
    enabled_log {
        category                  = "Service"
    }
    metric {
        category                  = "AllMetrics"
    }
}

resource "azurerm_monitor_diagnostic_setting" "automation_account" {
    name                          = "send-to-log-analytics"
    target_resource_id            = var.automation_account_id
    log_analytics_workspace_id    = azurerm_log_analytics_workspace.log_analytics_workspace.id

    enabled_log {
        category                  = "JobLogs"
    }
    enabled_log {
        category                  = "JobStreams"
    }
    metric {
        category                  = "AllMetrics"
    }
}
