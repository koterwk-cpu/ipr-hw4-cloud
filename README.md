# Домашнее задание 4

Котлечков Егор, группа 261

Ожидаемая оценка — 8 + 2 за Terraform. Инфраструктура уровня (балансировщик со
связанными ресурсами, backend-ВМ, правила доступа) описана в `tf/`. Скриншоты для бонуса за terraform на 6 баллов находятся в `screenshots\screenshots_6`

Инфраструктура развёрнута в Яндекс Облаке. После снятия скриншотов удалена командой
`terraform destroy`, текущих ресурсов в облаке нет.

## Структура репозитория

- `tf/` — Terraform-конфигурация (сеть, подсети, группы безопасности, ВМ, NLB).
- `tf/README.md` — переменные, учётные данные и команды запуска.
- `screenshots/` — скриншоты консоли и терминала по трём проверкам.
- `screenshots/screenshots_6` — скриншоты для бонуса за 6 баллов.

## Инфраструктура

Сеть `ipr-hw4-tf` с двумя подсетями в разных зонах доступности.

| Подсеть | Зона | CIDR |
| --- | --- | --- |
| `ipr-hw4-tf-subnet-a` | ru-central1-d | 10.130.0.0/24 |
| `ipr-hw4-tf-subnet-b` | ru-central1-a | 10.130.1.0/24 |

Виртуальные машины — 2 vCPU с долей 20%, 2 ГБ RAM, сетевой hdd 10 ГБ, образ
`ubuntu-2404-lts`.

| ВМ | Роль | Зона | IP |
| --- | --- | --- | --- |
| `ipr-jump-tf` | jump-хост для SSH | ru-central1-a | 46.21.245.140 |
| `ipr-web-1` | backend, контейнер vm-1 | ru-central1-d | 10.130.0.32 |
| `ipr-web-2` | backend, контейнер vm-2 | ru-central1-a | 10.130.1.24 |

У backend-ВМ публичных IP нет. При первой загрузке cloud-init устанавливает
`docker.io` и запускает образ из условия задания
`cr.yandex/crpnt321eg8cp4nfqpo0/cloud-hw4-web` (по digest). Контейнер `hw4-web`
слушает порт 8080, ответ содержит имя инстанса:

```
{"message": "Hello from vm-1", "hostname": "vm-1"}
```

Сетевой балансировщик `ipr-hw4-nlb` — обработчик принимает порт 80 и передаёт на
целевой порт 8080 (TCP), целевая группа `ipr-hw4-tg` из обеих backend-ВМ. Проверка
состояния — HTTP GET `/health` на порт 8080 каждые 10 с. Цель считается healthy
после двух успешных проб и unhealthy после трёх неуспешных.

## Схема инфраструктуры

```
                  клиент (белый IP /32)
              |                            |
       SSH 22 |                            |  HTTP 80
              v                            v
    +---------v---------+    +-------------v------------+
    |  ipr-jump-tf      |    |  NLB ipr-hw4-nlb         |
    |  публичный IP     |    |  публичный IP, порт 80   |
    |                   |    |  на цели 8080 (TCP)      |
    |  SG 22 от         |    |  hc GET /health (8080)   |
    |  0.0.0.0/0        |    |  каждые 10 с             |
    +---------+---------+    +-------+---------------+--+
              |                      |               |
              | SSH 22               |               |
              | (через ProxyJump)    |               |
              |                      |               |
              |               +------v---------+   +-v--------------+
              |               |  ipr-web-1     |   |  ipr-web-2     |
              +-------------->|  vm-1          |   |  vm-2          |
                              |  docker 8080   |   |  docker 8080   |
                              |  внутренний IP |   |  внутренний IP |
                              +----------------+   +----------------+

сеть ipr-hw4-tf (единая для всех ресурсов)
  - subnet-a 10.130.0.0/24 (ru-central1-d) - ipr-web-1
  - subnet-b 10.130.1.0/24 (ru-central1-a) - ipr-jump-tf, ipr-web-2
группа ipr-hw4-web-sg на web-ВМ
  - 22 разрешён только от jump-sg
  - 8080 разрешён белому IP клиента /32 и health checks NLB
    (диапазоны 198.18.235.0/24, 198.18.248.0/24)
```

## Настройки доступа

| Группа | Направление | Порт | Источник |
| --- | --- | --- | --- |
| `ipr-hw4-jump-sg` | входящий | 22/TCP | 0.0.0.0/0 |
| `ipr-hw4-jump-sg` | исходящий | любой | 0.0.0.0/0 |
| `ipr-hw4-web-sg` | входящий | 22/TCP | группа `ipr-hw4-jump-sg` |
| `ipr-hw4-web-sg` | входящий | 8080/TCP | 128.70.185.31/32, 198.18.235.0/24, 198.18.248.0/24 |
| `ipr-hw4-web-sg` | исходящий | любой | 0.0.0.0/0 |

Диапазоны 198.18.235.0/24 и 198.18.248.0/24 — адреса, с которых NLB выполняет
проверки состояния. Порт 8080 открыт клиентскому адресу, потому что внешний NLB не
подменяет исходный IP — до backend-ВМ доходит настоящий адрес клиента.

![Правила группы безопасности](screenshots/Правила%20группы%20безопасности.png)

## Проверка распределения запросов

Отправляем 8 запросов на адрес балансировщика.

```
for i in $(seq 8); do curl -s http://51.250.79.238/; echo; done
```

```
{"message": "Hello from vm-1", "hostname": "vm-1"}
{"message": "Hello from vm-2", "hostname": "vm-2"}
{"message": "Hello from vm-2", "hostname": "vm-2"}
{"message": "Hello from vm-1", "hostname": "vm-1"}
{"message": "Hello from vm-1", "hostname": "vm-1"}
{"message": "Hello from vm-1", "hostname": "vm-1"}
{"message": "Hello from vm-2", "hostname": "vm-2"}
{"message": "Hello from vm-1", "hostname": "vm-1"}
```

Ответы приходят с обеих ВМ.

![Чередование vm-1 vm-2](screenshots/Чередование%20vm-1%20vm-2.png)

Обе цели в целевой группе Healthy, обработчик порта 80 передаёт на целевой порт 8080.

![Цели NLB healthy](screenshots/Цели%20NLB%20healthy.png)

## Проверка отказа backend-ВМ

Останавливаем контейнер на `ipr-web-1` через jump-хост (ProxyJump) и повторяем
запросы.

```
ssh -J ubuntu@46.21.245.140 ubuntu@10.130.0.32 'sudo docker stop hw4-web'
sleep 40
for i in $(seq 8); do curl -s -m 5 http://51.250.79.238/; echo; done
```

40 секунд — три неуспешные проверки с интервалом 10 с, ВМ исключается из
балансировки. Все запросы обслуживает vm-2.

```
hw4-web
{"message": "Hello from vm-2", "hostname": "vm-2"}
{"message": "Hello from vm-2", "hostname": "vm-2"}
{"message": "Hello from vm-2", "hostname": "vm-2"}
{"message": "Hello from vm-2", "hostname": "vm-2"}
{"message": "Hello from vm-2", "hostname": "vm-2"}
{"message": "Hello from vm-2", "hostname": "vm-2"}
{"message": "Hello from vm-2", "hostname": "vm-2"}
{"message": "Hello from vm-2", "hostname": "vm-2"}
```

Запускаем контейнер обратно и повторяем запросы.

```
ssh -J ubuntu@46.21.245.140 ubuntu@10.130.0.32 'sudo docker start hw4-web'
sleep 40
for i in $(seq 6); do curl -s -m 5 http://51.250.79.238/; echo; done
```

```
hw4-web
{"message": "Hello from vm-1", "hostname": "vm-1"}
{"message": "Hello from vm-2", "hostname": "vm-2"}
{"message": "Hello from vm-1", "hostname": "vm-1"}
{"message": "Hello from vm-2", "hostname": "vm-2"}
{"message": "Hello from vm-1", "hostname": "vm-1"}
{"message": "Hello from vm-2", "hostname": "vm-2"}
```

vm-1 вернулась в целевую группу, ответы снова приходят с обеих ВМ.

![Вывод после остановки контейнера](screenshots/Вывод%20после%20остановки%20контейнера.png)

## Проверка отсутствия прямого доступа

У backend-ВМ нет публичных IP. Адрес есть только у jump-хоста.

![У web нет публичных ip](screenshots/У%20web%20нет%20публичных%20ip.png)

Порты 22 и 8080 в группе `ipr-hw4-web-sg` разрешены только от jump-хоста,
клиентского адреса и проверок NLB.

Подключаемся к прикладному порту backend-ВМ с jump-хоста — ВМ той же сети, которой
порт 8080 не разрешён.

```
ssh ubuntu@46.21.245.140 'curl -s -m 5 http://10.130.0.32:8080/ && echo FAIL || echo "OK: timeout"'
```

```
OK: timeout
```

Соединение не проходит, curl завершается по таймауту. Команда построена так, что
успешное подключение напечатало бы FAIL.

![Неуспешная попытка подключения](screenshots/Неуспешная%20попытка%20подключения.png)

## Удаление

После снятия скриншотов инфраструктура удалена.

```
cd tf
terraform destroy
```
