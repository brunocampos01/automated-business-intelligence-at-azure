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

variable "sas_rotation_days" {
    type = number
}

variable "tags" {
    type = map(string)
}
