variable "name_prefix" {
    description = "Prefix of the Automation Account and runbook names, e.g. product-clientaa."
    type        = string
}

variable "location" {
    type = string
}

variable "resource_group_name" {
    type = string
}

variable "application_user_login" {
    type = string
}

variable "application_user_password" {
    type      = string
    sensitive = true
}

variable "smtp_username" {
    type = string
}

variable "smtp_password" {
    type      = string
    sensitive = true
}

variable "timezone" {
    type    = string
    default = "E. South America Standard Time"
}

variable "tags" {
    type = map(string)
}
