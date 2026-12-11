variable "name_prefix" {
    type = string
}

variable "location" {
    type = string
}

variable "resource_group_name" {
    type = string
}

variable "retention_in_days" {
    type = number
}

variable "analysis_services_id" {
    description = "Resource id of the Analysis Services server to monitor."
    type        = string
}

variable "automation_account_id" {
    description = "Resource id of the Automation Account to monitor."
    type        = string
}

variable "tags" {
    type = map(string)
}
