variable "python_executable" {
    type = string
}

variable "product_name" {
    type = string
}

variable "client_name_lower" {
    type = string
}

variable "location" {
    type = string
}

variable "data_source" {
    type = string
}

variable "list_admins" {
    description = "Comma-separated logins (a string, because it is passed to the generator as one argument)."
    type        = string
}

variable "list_readers" {
    description = "Comma-separated logins (a string, because it is passed to the generator as one argument)."
    type        = string
}

variable "email_from" {
    type = string
}

variable "email_to" {
    type = string
}

variable "smtp_server" {
    type = string
}

variable "smtp_port" {
    type = string
}

variable "large_volume_table" {
    type = string
}

variable "column_to_split" {
    type = string
}

variable "total_month" {
    type = string
}
