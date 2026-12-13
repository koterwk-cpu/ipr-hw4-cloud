# Terraform

Разворачивает инфраструктуру, описанную в корневом README. Провайдер
`yandex-cloud/yandex`, версия зафиксирована в `.terraform.lock.hcl`.

## Состав конфигурации

- `yandex_vpc_network.hw4` — сеть
- `yandex_vpc_subnet.hw4_a`, `hw4_b` — подсети
- `yandex_vpc_gateway.nat`, `yandex_vpc_route_table.nat` — NAT-шлюз и
  маршрут 0.0.0.0/0
- `yandex_vpc_security_group.jump`, `.web` — группы безопасности
- `yandex_compute_instance.jump`, `web1`, `web2` — ВМ
- `yandex_lb_target_group.hw4`,
  `yandex_lb_network_load_balancer.nlb` — целевая группа и балансировщик

## Переменные

| Переменная | По умолчанию | Значение |
| --- | --- | --- |
| `cloud_id` | — | идентификатор облака |
| `folder_id` | — | идентификатор каталога |
| `zone` | — | зона доступности по умолчанию, `ru-central1-a` |
| `sa_key_file` | — | путь к authorized key сервисного аккаунта |
| `ssh_public_key` | — | публичный SSH-ключ (строка), пользователь ВМ `ubuntu` |
| `client_ip` | — | белый IP клиента |
| `provision_internet` | `false` | цеплять ли к подсетям маршрут через NAT-шлюз |

Пример `terraform.tfvars`:

```
cloud_id           = "b1g..."
folder_id          = "b1g..."
zone               = "ru-central1-a"
sa_key_file        = "sa-key.json"
ssh_public_key     = "ssh-ed25519 AAAA... user@laptop"
client_ip          = "203.0.113.10"
provision_internet = true
```

## Подготовка учётных данных

1. Создать сервисный аккаунт с ролью `editor` в каталоге (в консоли,
   раздел IAM, Сервисные аккаунты).
2. Создать authorized key и положить в `tf/`.

   ```
   yc iam key create --service-account-name <имя> -o tf/sa-key.json
   ```

3. Узнать идентификаторы облака и каталога.

   ```
   yc cloud list
   yc folder list
   ```

4. Узнать клиентский адрес для переменной `client_ip`.

   ```
   curl ifconfig.me
   ```

`sa-key.json`, `terraform.tfvars` исключены из репозитория через
`.gitignore`.

## Запуск

```
cd tf
terraform init
terraform plan
terraform apply
```

На первый apply требуется `provision_internet = true` — при первой загрузке
cloud-init скачивает пакеты и образ, для этого подсетям нужен маршрут через
NAT-шлюз. После подъёма достаточно вернуть `false` и повторить `apply`.
Маршрут из подсетей убирается, для работы сервиса и проверок интернет
backend-ВМ не нужен.

Удаление — `terraform destroy`.

## Проверка

Адреса — из выходных значений (`jump_external_ip`, `jump_internal_ip`,
`web1_internal_ip`, `web2_internal_ip`, `nlb_external_ip`). Сценарии
проверок описаны в корневом README.

```
curl http://$(terraform output -raw nlb_external_ip)/
ssh -J ubuntu@$(terraform output -raw jump_external_ip) \
    ubuntu@$(terraform output -raw web1_internal_ip)
```
