locals {
    root          = abspath("${path.module}/..")
    runbook_names = [
        "create-db-as-runbook.ps1",
        "apply-roles-as-runbook.ps1",
        "restore-bkp-as-runbook.ps1",
        "send-email-runbook.ps1",
        "start-stop-as-runbook.ps1",
        "update-bkp-as-runbook.ps1",
        "process-large-volume-tables-as-runbook.ps1",
        "daily-process-partitions-as-runbook.ps1",
        "monthly-process-partitions-as-runbook.ps1",
    ]
    generated_files = [
        for name in local.runbook_names :
        "${local.root}/azure_automation_account/runbooks/${var.product_name}-${var.client_name_lower}-${name}"
    ]
    template_files = concat(
        tolist(fileset(path.module, "runbooks/*.ps1")),
        tolist(fileset(path.module, "tmsl_mp/*.json")),
        ["generate_scripts.py"],
    )
}

# Generates the runbooks and TMSL files read by the other modules.
# Runs again when an input, a template or the generator changes, or when a
# generated file is missing (for example after a fresh clone).
resource "terraform_data" "generate_scripts" {
    triggers_replace = {
        inputs        = sha1(jsonencode([
            var.product_name, var.client_name_lower, var.location, var.data_source,
            var.list_admins, var.list_readers, var.large_volume_table,
            var.column_to_split, var.total_month, var.email_from, var.email_to,
            var.smtp_server, var.smtp_port,
        ]))
        templates     = sha1(join(",", [for f in local.template_files : filesha1("${path.module}/${f}")]))
        partitions    = sha1(join(",", fileset("${local.root}/azure_analysis_services/partitions", "*.sql")))
        files_present = alltrue([for f in local.generated_files : fileexists(f)])
    }

    provisioner "local-exec" {
        # Values go through environment variables, not arguments: quoting is
        # not portable between cmd.exe (Windows) and /bin/sh (Linux/macOS).
        command     = "${var.python_executable} generate_scripts.py"
        working_dir = path.module
        environment = {
            GENERATE_DATA_SOURCE        = var.data_source
            GENERATE_PRODUCT_NAME       = var.product_name
            GENERATE_CLIENT_NAME        = var.client_name_lower
            GENERATE_LOCATION           = var.location
            GENERATE_LIST_ADMINS        = var.list_admins
            GENERATE_LIST_READERS       = var.list_readers
            GENERATE_LARGE_VOLUME_TABLE = var.large_volume_table
            GENERATE_COLUMN_TO_SPLIT    = var.column_to_split
            GENERATE_TOTAL_MONTH        = var.total_month
            GENERATE_EMAIL_FROM         = var.email_from
            GENERATE_EMAIL_TO           = var.email_to
            GENERATE_SMTP_SERVER        = var.smtp_server
            GENERATE_SMTP_PORT          = var.smtp_port
        }
    }
}
