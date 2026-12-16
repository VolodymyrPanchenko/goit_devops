# Terraform: универсальный модуль RDS / Aurora

## Текущий результат

Реализованы оба режима:

- `use_aurora=false`: одна обычная RDS PostgreSQL / MySQL.
- `use_aurora=true`: Aurora PostgreSQL / MySQL Cluster с одним writer-инстансом.

Оба режима последовательно развёрнуты и проверены в AWS в регионе `us-west-2`:
сначала обычная RDS PostgreSQL 16.13, затем Aurora PostgreSQL 16.13 с одним writer.
Для каждого режима подтверждены состояние `available`, приватность, шифрование
и отсутствие расхождений с кодом (`terraform plan`: `No changes`).
Последний проверенный режим инфраструктуры - Aurora; обычная RDS удалена при переключении.
SQL-подключение к базам пока не проверялось.

## Схема

```text
Корневая конфигурация
├── module.vpc
│   ├── VPC: 10.20.0.0/16
│   ├── Приватная подсеть: 10.20.0.0/24, us-west-2a
│   ├── Приватная подсеть: 10.20.1.0/24, us-west-2b
│   └── Таблица маршрутизации и две привязки
└── module.rds
    ├── DB Subnet Group: обе подсети
    ├── Security Group: вход закрыт по умолчанию
    ├── DB Parameter Group: семейство выбранного движка
    └── Один из вариантов:
        ├── RDS instance
        └── Aurora Cluster + Cluster Parameter Group + один writer
```

В сети нет Internet Gateway, NAT Gateway и маршрутов в интернет.
Security Group разрешает подключения только от явно указанных Security Group клиентов
в этой VPC: PostgreSQL на порту 5432 или MySQL на порту 3306.
По умолчанию список клиентов пуст. Общего исходящего правила нет;
ответы на разрешённые входящие соединения пропускаются состоянием соединения.

## Где задавать настройки

`variables.tf` объявляет переменные, их типы, описание и значения по умолчанию.
`terraform.tfvars` содержит локальные настройки и загружается автоматически.
Он исключён из Git. Пример настроек RDS: `terraform.tfvars.example`.

`aurora.tfvars.example` содержит переопределения для Aurora и НЕ загружается автоматически.
Для его использования нужно явно передать `-var-file`.
В рабочем каталоге `terraform.tfvars` оставлен в режиме обычной RDS,
поэтому для управления текущим развёртыванием Aurora используется `-var-file=aurora.tfvars.example`.
В архив включены только примеры, локального terraform.tfvars и state в нём нет.

## Как проверить код

В PowerShell из каталога `lesson-db-module`:

```powershell
terraform fmt -check -recursive
terraform validate
terraform test -no-color
```

Ожидаемый результат:

- `fmt`: без вывода, код 0.
- `validate`: `Success! The configuration is valid.`
- `test`: `Success! 20 passed, 0 failed.`

Все тесты используют `mock_provider "aws"` и `command = plan`.
Реальные ресурсы не создаются, credentials AWS для тестов не нужны.
Проверяются сеть, группы, разрешения, оба типа БД, настройки инстанса и кластера,
управляемый пароль, резервные копии, несовместимые версии и некорректные настройки.

Если зависимости не установлены или проект скопирован в другой каталог:

```powershell
terraform init -backend=false
```

Требуется Terraform >= 1.7 и < 2.0, AWS provider 6.x.
На текущем компьютере: Terraform 1.17.2, provider 6.74.0.
Lock-файл содержит локальную контрольную сумму для Windows AMD64. Для другой платформы
дополни его через `terraform providers lock -platform=<платформа>` при доступе к Registry.

## Как проверить реальные планы

Проверка соответствия инфраструктуры выбранному режиму RDS:

```powershell
terraform plan -input=false
```

Для уже развёрнутой RDS ожидается `No changes.` Если сейчас развёрнута Aurora,
эта команда предложит обратное переключение на RDS; не применяй такой план без намерения сменить режим.
На чистом state обычный режим содержит 10 ресурсов к созданию.

Проверка Aurora без изменения terraform.tfvars:

```powershell
terraform plan -input=false '-var-file=aurora.tfvars.example'
```

Кавычки вокруг аргумента нужны для корректной передачи имени файла в PowerShell.
После развёртывания Aurora ожидается `No changes.`
На этапе переключения с RDS был проверен и применён следующий план:

```text
Plan: 4 to add, 0 to change, 2 to destroy.
```

Создаются Aurora Cluster, writer, кластерная группа параметров и новая группа
параметров инстанса. Удаляются обычная RDS и старая группа параметров PostgreSQL.
VPC, подсети, Security Group и DB Subnet Group сохраняются.
На чистом state режим Aurora содержит 12 ресурсов к созданию.

`plan` ничего не создаёт и не удаляет. `apply` выполняет показанные действия.
Переключение не переносит данные. Учебные настройки используют
`skip_final_snapshot=true`: удаление не создаёт финального снимка.
Если нужно сохранить данные, сначала отдельно настрой и примени политику финального
снимка в обычном режиме RDS либо создай снимок до переключения.

Сохранённые планы не входят в сдачу. После изменения кода, настроек или state
план нужно построить заново.

Чтобы после реального переключения обычный `terraform plan` не предлагал вернуться к RDS,
перенеси значения из `aurora.tfvars.example` в `terraform.tfvars` либо последовательно
используй один и тот же аргумент `-var-file` и для plan, и для apply, и для destroy.

## Настройки Aurora из примера

```hcl
use_aurora             = true
engine                 = "postgres"
engine_version         = "16.13"
parameter_group_family = "aurora-postgresql16"
instance_class         = "db.t4g.medium"
backup_retention_period = 1
```

Кластер: `lesson-db-module-aurora`.
Инстанс: `lesson-db-module-aurora-writer`.
Единственный инстанс автоматически получает роль writer; reader-инстансов нет.
`db.t3.micro` из примера обычной RDS для Aurora не подходит.

`allocated_storage` применяется только к обычной RDS. Хранилищем Aurora управляет сервис.
`multi_az` относится к резервному инстансу обычной RDS и не добавляет реплики Aurora.
Один writer Aurora не означает наличие второго вычислительного инстанса для failover.
Минимальное хранение резервных копий Aurora - 1 день; 0 отклоняется при планировании.

Пароль в обоих режимах генерируется RDS и хранится в Secrets Manager.
В Terraform передаётся username, но не пароль; в outputs возвращается только ARN секрета.
После переключения будет новый секрет и новый адрес подключения.
RDS/Aurora и Secrets Manager создают расходы после запуска.

## Проверка развёрнутой Aurora

Команды ниже предназначены для уже созданного кластера:

```powershell
terraform output
aws rds describe-db-clusters --db-cluster-identifier lesson-db-module-aurora --region us-west-2 --query "DBClusters[0].{Status:Status,Engine:Engine,Encrypted:StorageEncrypted,Members:DBClusterMembers[].{Id:DBInstanceIdentifier,Writer:IsClusterWriter}}" --output json
aws rds describe-db-instances --db-instance-identifier lesson-db-module-aurora-writer --region us-west-2 --query "DBInstances[0].{Status:DBInstanceStatus,Public:PubliclyAccessible,Class:DBInstanceClass}" --output table
terraform plan -input=false '-var-file=aurora.tfvars.example'
```

Ожидается: кластер `available`, движок `aurora-postgresql`, `Encrypted=true`,
один участник с `Writer=true`; инстанс `available`, `Public=False`, класс `db.t4g.medium`.
Итоговый plan должен показывать `No changes.`

Для SQL-проверки нужен клиент внутри VPC и его Security Group в
`allowed_security_group_ids`. Прямое подключение с домашнего компьютера не предусмотрено.
Доступ для SQL-проверки подготовим отдельно.

## Переменные корневой конфигурации

| Переменная | Тип | По умолчанию | Назначение |
| --- | --- | --- | --- |
| `aws_region` | string | `us-west-2` | Регион AWS |
| `project_name` | string | `lesson-db-module` | Префикс имён и тег проекта |
| `vpc_cidr` | string | `10.20.0.0/16` | IPv4 CIDR сети, /16-/20 |
| `availability_zones` | list(string) | us-west-2a, us-west-2b | Две разные зоны в выбранном регионе |
| `use_aurora` | bool | false | RDS или Aurora с одним writer |
| `engine` | string | postgres | postgres или mysql |
| `parameter_group_family` | string | postgres16 | Семейство движка и версии |
| `engine_version` | string | 16 | Версия; для Aurora укажи полную доступную версию |
| `instance_class` | string | db.t3.micro | Для Aurora из примера: db.t4g.medium |
| `allocated_storage` | number | 20 | gp3 диск RDS, ГиБ; не используется Aurora |
| `db_name` | string | appdb | Имя создаваемой базы |
| `username` | string | dbadmin | Главный пользователь, пароль генерируется сервисом |
| `multi_az` | bool | false | Резервный инстанс обычной RDS |
| `backup_retention_period` | number | 1 | RDS: 0-35 дней, Aurora: 1-35 |
| `allowed_security_group_ids` | set(string) | [] | Клиенты в этой VPC, которым разрешено подключение |
| `db_parameters` | map(object) | {} | Переопределения параметров инстанса |
| `cluster_parameters` | map(object) | {} | Параметры кластера Aurora |
| `deletion_protection` | bool | false | Защита от удаления |
| `skip_final_snapshot` | bool | true | Пропустить финальный снимок для учебной базы |
| `final_snapshot_identifier` | string или null | null | Уникальное имя снимка при skip_final_snapshot=false |

Базовые параметры PostgreSQL: `max_connections=100`, `log_statement=ddl`, `work_mem=4096` КБ.
Для MySQL: `max_connections=100`, `slow_query_log=1`.
Это учебные значения; их нужно подбирать под нагрузку и размер инстанса.
Все базовые параметры применяются с `pending-reboot`.
Параметры кластерной группы Aurora по умолчанию не переопределяются.

Пример переопределения параметра:

```hcl
db_parameters = {
  max_connections = {
    value        = "150"
    apply_method = "pending-reboot"
  }
}
```

`apply_method` принимает immediate или pending-reboot (по умолчанию).
Кластерные настройки задаются так же в `cluster_parameters`.

## Совместимость настроек

| Режим | engine | parameter_group_family | engine_version |
| --- | --- | --- | --- |
| RDS PostgreSQL | postgres | postgres16 | 16 или полная минорная версия |
| Aurora PostgreSQL | postgres | aurora-postgresql16 | 16.13 из проверенного примера |
| RDS MySQL | mysql | mysql8.0 | 8.0 или полная минорная версия |
| Aurora MySQL | mysql | aurora-mysql8.0 | Полная версия AWS вида 8.0.mysql_aurora.3.x.y |

Версию и класс нужно проверять на доступность в выбранном регионе.
Реальные метаданные проверены для PostgreSQL; ветки MySQL проверены mock-тестами.

## Повторное использование и outputs

Пример подключения обоих модулей находится в `main.tf`. Минимальное подключение
модуля БД в проекте с уже определённым модулем VPC:

```hcl
module "rds" {
  source = "./modules/rds"

  name                   = "example-db"
  vpc_id                 = module.vpc.vpc_id
  subnet_ids             = module.vpc.private_subnet_ids
  use_aurora             = false
  engine                 = "postgres"
  engine_version         = "16"
  parameter_group_family = "postgres16"
  instance_class         = "db.t3.micro"
}
```

Для Aurora в этом примере замени `use_aurora` на true, семейство на
`aurora-postgresql16`, версию на `16.13`, класс на `db.t4g.medium`.
При наличии готовой VPC вместо outputs module.vpc передай её ID и ID подсетей.
Для `modules/rds` в существующей сети обязательны name, vpc_id и subnet_ids.
Подсети должны находиться в указанной VPC, минимум в двух разных зонах.

Общие outputs: `vpc_id`, `private_subnet_ids`, `db_subnet_group_name`,
`db_security_group_id`, `db_parameter_group_name`, `cluster_parameter_group_name`.
Последний равен null в режиме обычной RDS.

Outputs подключения одинаковы для обоих режимов: `db_identifier`, `db_address`
(DNS без порта), `db_endpoint` (DNS с портом), `db_port`, `db_name`,
`master_user_secret_arn`. У Aurora db_identifier - идентификатор кластера,
а адрес относится к writer endpoint кластера. `writer_identifier` содержит ID
writer-инстанса Aurora и равен null для обычной RDS.

Секреты, tfvars, state, `.terraform` и сохранённые планы исключены из Git.
Примеры `*.tfvars.example` и `.terraform.lock.hcl` сохраняем в Git.
Backend пока локальный; перенос state в S3 + DynamoDB из структуры задания - отдельный шаг.

## Выполненные проверки

- Обычная RDS создана пользователем, проверены available, приватность, шифрование и No changes.
- validate и 20 mock-тестов прошли.
- До переключения, с настройками обычной RDS, plan после добавления кода Aurora: No changes.
- План переключения Aurora: 4 к созданию, 0 изменений, 2 к удалению; применён пользователем.
- Aurora Cluster: available, StorageEncrypted=true, один участник с IsClusterWriter=true.
- Writer Aurora: available, PubliclyAccessible=false.
- После запуска Aurora `terraform plan -var-file=aurora.tfvars.example`: No changes.
- AWS API подтвердил в us-west-2 Aurora PostgreSQL 16.13, семейство aurora-postgresql16,
  класс db.t4g.medium и допустимость базовых параметров инстанса.

## Удаление учебной инфраструктуры

Для режима Aurora используй тот же файл настроек:

```powershell
terraform destroy '-var-file=aurora.tfvars.example'
```

Удаляются все ресурсы этого state, включая сеть и базу. Финальный снимок
при настройках примера не сохраняется. Проверка подключения SQL не входит
в подтверждённые результаты этой работы.

## Состав сдачи

Ветка Git: `lesson-db-module`.
ZIP содержит исходный Terraform-код, README, примеры переменных, lock-файл и тесты.
В архив не включены `.git`, `.terraform`, state, локальные `.tfvars`, секреты и планы.
Для нового развёртывания из архива сначала выполни `terraform init -backend=false`,
затем выбери один режим и проверь `terraform plan` с соответствующими настройками.
Не используй распакованный архив как замену рабочему каталогу для управления уже
созданными ресурсами: state в архиве отсутствует.

## Документация

- [Mock-тесты Terraform](https://developer.hashicorp.com/terraform/language/tests/mocking)
- [RDS instance](https://github.com/hashicorp/terraform-provider-aws/blob/v6.74.0/website/docs/r/db_instance.html.markdown)
- [Aurora Cluster](https://github.com/hashicorp/terraform-provider-aws/blob/v6.74.0/website/docs/r/rds_cluster.html.markdown)
- [Aurora writer instance](https://github.com/hashicorp/terraform-provider-aws/blob/v6.74.0/website/docs/r/rds_cluster_instance.html.markdown)
- [Управляемый пароль RDS](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-secrets-manager.html)
