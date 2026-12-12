variable "cloud_id" { type = string }
variable "folder_id" { type = string }
variable "zone" { type = string }
variable "sa_key_file" { type = string }
variable "ssh_public_key" { type = string }
variable "client_ip" { type = string }

variable "provision_internet" {
  type    = bool
  default = false
}