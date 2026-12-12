output "jump_external_ip" {
  value = yandex_compute_instance.jump.network_interface.0.nat_ip_address
}

output "jump_internal_ip" {
  value = yandex_compute_instance.jump.network_interface.0.ip_address
}

output "web1_internal_ip" {
  value = yandex_compute_instance.web1.network_interface.0.ip_address
}

output "web2_internal_ip" {
  value = yandex_compute_instance.web2.network_interface.0.ip_address
}

output "nlb_external_ip" {
  value = tolist(tolist(yandex_lb_network_load_balancer.nlb.listener)[0].external_address_spec)[0].address
}