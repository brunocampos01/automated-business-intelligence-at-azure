variable "product_name" {
    type = string
}

variable "client_name_lower" {
    type = string
}

variable "location" {
    type = string
}

variable "resource_group_name" {
    type = string
}

variable "sku" {
    type    = string
    default = "S0"
}

variable "admin_users" {
    type = list(string)
}

variable "backup_container_uri" {
    description = "Backup container URL including its SAS token."
    type        = string
    sensitive   = true
}

variable "enable_power_bi_service" {
    type    = bool
    default = true
}

variable "allowed_ip_ranges" {
    type = list(object({
        name  = string
        start = string
        end   = string
    }))
    default = []
}

variable "tags" {
    type = map(string)
}
