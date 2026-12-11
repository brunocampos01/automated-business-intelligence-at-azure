#******************************************************************************
# Azure service principal used by Terraform
#******************************************************************************
variable "subscription_id" {
    description = "Azure subscription id."
    type        = string
}

variable "client_id" {
    description = "Application id of the Terraform service principal."
    type        = string
}

variable "client_secret" {
    description = "Secret of the Terraform service principal."
    type        = string
    sensitive   = true
}

variable "tenant_id" {
    description = "Azure tenant id."
    type        = string
}

#******************************************************************************
# Naming
#******************************************************************************
variable "location" {
    description = "Azure region of every resource."
    type        = string
}

variable "product_name" {
    description = "Product name. Lower-case letters and digits only (used in storage and Analysis Services names)."
    type        = string

    validation {
        condition     = can(regex("^[a-z][a-z0-9]*$", var.product_name))
        error_message = "product_name must start with a letter and contain only lower-case letters and digits."
    }
}

variable "client_name_lower" {
    description = "Client name. Lower-case letters and digits only."
    type        = string

    validation {
        condition     = can(regex("^[a-z0-9]+$", var.client_name_lower))
        error_message = "client_name_lower must contain only lower-case letters and digits."
    }
}

variable "product_client_name" {
    description = "Resource group name without the -rg suffix, e.g. product-ClientAA."
    type        = string
}

variable "tags" {
    description = "Tags applied to every resource."
    type        = map(string)
    default     = {}
}

#******************************************************************************
# Automation Account credentials
#******************************************************************************
variable "application_user_login" {
    description = "Azure AD user that runbooks use to run TMSL on Analysis Services. Cannot be the Terraform service principal."
    type        = string
}

variable "application_user_password" {
    description = "Password of application_user_login."
    type        = string
    sensitive   = true
}

#******************************************************************************
# Failure emails
#******************************************************************************
variable "email_from" {
    description = "Sender of the failure email."
    type        = string
}

variable "email_to" {
    description = "Receiver of the failure email."
    type        = string
}

variable "smtp_server" {
    description = "SMTP server host."
    type        = string
}

variable "smtp_port" {
    description = "SMTP server port."
    type        = string
    default     = "587"
}

variable "smtp_username" {
    description = "SMTP user."
    type        = string
}

variable "smtp_password" {
    description = "SMTP password."
    type        = string
    sensitive   = true
}

#******************************************************************************
# Analysis Services
#******************************************************************************
variable "data_source" {
    description = "Source database of the model: oracle or postgresql."
    type        = string

    validation {
        condition     = contains(["oracle", "postgresql"], var.data_source)
        error_message = "data_source must be oracle or postgresql."
    }
}

variable "large_volume_table" {
    description = "Table split into monthly partitions. Must match a file in azure_analysis_services/partitions/."
    type        = string
}

variable "column_to_split" {
    description = "Column (yyyyMM) used in the WHERE clause of each monthly partition."
    type        = string
}

variable "total_month" {
    description = "Number of months kept in Analysis Services."
    type        = string
    default     = "12"

    validation {
        condition     = can(regex("^[1-9][0-9]*$", var.total_month))
        error_message = "total_month must be a positive integer."
    }
}

variable "list_admins" {
    description = "Comma-separated logins of the database Administrators role."
    type        = string
}

variable "list_readers" {
    description = "Comma-separated logins of the database Readers role."
    type        = string
}

variable "list_admins_global" {
    description = "Server administrators of Analysis Services."
    type        = list(string)
}

variable "allowed_ip_ranges" {
    description = "Public IP ranges allowed through the Analysis Services firewall. Empty = only Power BI (if enabled)."
    type = list(object({
        name  = string
        start = string
        end   = string
    }))
    default = []
}

#******************************************************************************
# Other settings
#******************************************************************************
variable "sas_rotation_days" {
    description = "Days until the backup SAS token is rotated. Run terraform apply before it expires."
    type        = number
    default     = 365
}

variable "log_retention_days" {
    description = "Retention of the Log Analytics workspace."
    type        = number
    default     = 30
}

variable "python_executable" {
    description = "Python command used to generate the scripts (python on Windows, python3 on Linux/macOS)."
    type        = string
    default     = "python"
}
