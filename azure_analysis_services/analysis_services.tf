resource "azurerm_analysis_services_server" "analysis_services_server" {
    name                        = "${var.product_name}${var.client_name_lower}"
    location                    = var.location
    resource_group_name         = var.resource_group_name
    sku                         = var.sku
    admin_users                 = var.admin_users
    backup_blob_container_uri   = var.backup_container_uri
    querypool_connection_mode   = "All"
    enable_power_bi_service     = var.enable_power_bi_service
    tags                        = var.tags

    # Only the listed ranges are allowed. No rule = no public client access
    # (Power BI still connects when enable_power_bi_service is true).
    dynamic "ipv4_firewall_rule" {
        for_each                = var.allowed_ip_ranges
        content {
            name                = ipv4_firewall_rule.value.name
            range_start         = ipv4_firewall_rule.value.start
            range_end           = ipv4_firewall_rule.value.end
        }
    }

    lifecycle {
        precondition {
            condition     = can(regex("^[a-z][a-z0-9]{2,62}$", "${var.product_name}${var.client_name_lower}"))
            error_message = "product_name + client_name_lower must be 3-63 lower-case letters and digits, starting with a letter."
        }
    }
}
