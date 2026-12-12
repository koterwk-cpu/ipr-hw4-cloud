resource "yandex_vpc_network" "hw4" {
  name = "ipr-hw4-tf"
}

resource "yandex_vpc_subnet" "hw4_a" {
  name           = "ipr-hw4-tf-subnet-a"
  zone           = "ru-central1-d"
  network_id     = yandex_vpc_network.hw4.id
  v4_cidr_blocks = ["10.130.0.0/24"]
  route_table_id = var.provision_internet ? yandex_vpc_route_table.nat.id : null
}

resource "yandex_vpc_subnet" "hw4_b" {
  name           = "ipr-hw4-tf-subnet-b"
  zone           = "ru-central1-a"
  network_id     = yandex_vpc_network.hw4.id
  v4_cidr_blocks = ["10.130.1.0/24"]
  route_table_id = var.provision_internet ? yandex_vpc_route_table.nat.id : null
}

resource "yandex_vpc_gateway" "nat" {
  name = "ipr-hw4-nat-gw"
  shared_egress_gateway {}
}

resource "yandex_vpc_route_table" "nat" {
  name       = "ipr-hw4-nat-rt"
  network_id = yandex_vpc_network.hw4.id

  static_route {
    destination_prefix = "0.0.0.0/0"
    gateway_id         = yandex_vpc_gateway.nat.id
  }
}

resource "yandex_vpc_security_group" "jump" {
  name       = "ipr-hw4-jump-sg"
  network_id = yandex_vpc_network.hw4.id

  ingress {
    protocol       = "TCP"
    port           = 22
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    protocol       = "ANY"
    from_port      = 0
    to_port        = 65535
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "yandex_vpc_security_group" "web" {
  name       = "ipr-hw4-web-sg"
  network_id = yandex_vpc_network.hw4.id

  ingress {
    protocol          = "TCP"
    port              = 22
    security_group_id = yandex_vpc_security_group.jump.id
  }

  ingress {
    protocol       = "TCP"
    port           = 8080
    v4_cidr_blocks = ["${var.client_ip}/32", "198.18.235.0/24", "198.18.248.0/24"]
  }

  egress {
    protocol       = "ANY"
    from_port      = 0
    to_port        = 65535
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

data "yandex_compute_image" "ubuntu" {
  family = "ubuntu-2404-lts"
}

resource "yandex_compute_instance" "jump" {
  name        = "ipr-jump-tf"
  zone        = "ru-central1-a"
  platform_id = "standard-v3"

  allow_stopping_for_update = true

  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 10
      type     = "network-hdd"
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.hw4_b.id
    nat                = true
    security_group_ids = [yandex_vpc_security_group.jump.id]
  }

  metadata = {
    ssh-keys = "ubuntu:${var.ssh_public_key}"
  }
}

resource "yandex_compute_instance" "web1" {
  name        = "ipr-web-1"
  zone        = "ru-central1-d"
  platform_id = "standard-v3"

  allow_stopping_for_update = true

  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 10
      type     = "network-hdd"
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.hw4_a.id
    nat                = false
    security_group_ids = [yandex_vpc_security_group.web.id]
  }

  metadata = {
    ssh-keys  = "ubuntu:${var.ssh_public_key}"
    user-data = <<-EOF
      #cloud-config
      packages:
        - docker.io
      runcmd:
        - systemctl enable docker
        - systemctl start docker
        - docker pull cr.yandex/crpnt321eg8cp4nfqpo0/cloud-hw4-web@sha256:a9b522db163bc8ec68d9fd91f5cde481109f737d81276914f66dc7ddd2f4294a
        - docker run -d --name hw4-web --restart unless-stopped -p 8080:8080 -e INSTANCE_NAME=vm-1 cr.yandex/crpnt321eg8cp4nfqpo0/cloud-hw4-web@sha256:a9b522db163bc8ec68d9fd91f5cde481109f737d81276914f66dc7ddd2f4294a
    EOF
  }
}

resource "yandex_compute_instance" "web2" {
  name        = "ipr-web-2"
  zone        = "ru-central1-a"
  platform_id = "standard-v3"

  allow_stopping_for_update = true

  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 10
      type     = "network-hdd"
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.hw4_b.id
    nat                = false
    security_group_ids = [yandex_vpc_security_group.web.id]
  }

  metadata = {
    ssh-keys  = "ubuntu:${var.ssh_public_key}"
    user-data = <<-EOF
      #cloud-config
      packages:
        - docker.io
      runcmd:
        - systemctl enable docker
        - systemctl start docker
        - docker pull cr.yandex/crpnt321eg8cp4nfqpo0/cloud-hw4-web@sha256:a9b522db163bc8ec68d9fd91f5cde481109f737d81276914f66dc7ddd2f4294a
        - docker run -d --name hw4-web --restart unless-stopped -p 8080:8080 -e INSTANCE_NAME=vm-2 cr.yandex/crpnt321eg8cp4nfqpo0/cloud-hw4-web@sha256:a9b522db163bc8ec68d9fd91f5cde481109f737d81276914f66dc7ddd2f4294a
    EOF
  }
}

resource "yandex_lb_target_group" "web" {
  name = "ipr-hw4-tg"

  target {
    subnet_id = yandex_vpc_subnet.hw4_a.id
    address   = yandex_compute_instance.web1.network_interface.0.ip_address
  }

  target {
    subnet_id = yandex_vpc_subnet.hw4_b.id
    address   = yandex_compute_instance.web2.network_interface.0.ip_address
  }
}

resource "yandex_lb_network_load_balancer" "nlb" {
  name = "ipr-hw4-nlb"

  listener {
    name        = "http-listener"
    port        = 80
    target_port = 8080
    protocol    = "tcp"

    external_address_spec {}
  }

  attached_target_group {
    target_group_id = yandex_lb_target_group.web.id

    healthcheck {
      name = "http-health-check"
      http_options {
        port = 8080
        path = "/health"
      }
      interval            = 10
      timeout             = 5
      healthy_threshold   = 2
      unhealthy_threshold = 3
    }
  }
}