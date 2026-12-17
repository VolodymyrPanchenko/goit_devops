# Terraform: універсальний модуль RDS / Aurora

## Поточний результат

Реалізовано обидва режими:

- `use_aurora=false`: одна звичайна RDS PostgreSQL / MySQL.
- `use_aurora=true`: Aurora PostgreSQL / MySQL Cluster з одним writer-інстансом.

Обидва режими послідовно розгорнуто й перевірено в AWS у регіоні `us-west-2`:
спочатку звичайну RDS PostgreSQL 16.13, потім Aurora PostgreSQL 16.13 з одним writer.
Для кожного режиму підтверджено стан `available`, відсутність публічного доступу,
шифрування та відповідність конфігурації (`terraform plan`: `No changes`).
Останній перевірений режим інфраструктури - Aurora; звичайну RDS видалено під час перемикання.
SQL-підключення до баз даних ще не перевірялося.

## Схема

```text
Коренева конфігурація
├── module.vpc
│   ├── VPC: 10.20.0.0/16
│   ├── Приватна підмережа: 10.20.0.0/24, us-west-2a
│   ├── Приватна підмережа: 10.20.1.0/24, us-west-2b
│   └── Таблиця маршрутизації та дві прив'язки
└── module.rds
    ├── DB Subnet Group: обидві підмережі
    ├── Security Group: вхідний доступ закрито за замовчуванням
    ├── DB Parameter Group: сімейство обраного рушія
    └── Один із варіантів:
        ├── RDS instance
        └── Aurora Cluster + Cluster Parameter Group + один writer
```

У мережі немає Internet Gateway, NAT Gateway і маршрутів до інтернету.
Security Group дозволяє підключення лише від явно зазначених Security Group клієнтів
у цій VPC: PostgreSQL на порту 5432 або MySQL на порту 3306.
За замовчуванням список клієнтів порожній. Загального правила вихідного доступу немає;
відповіді на дозволені вхідні з'єднання пропускаються завдяки відстеженню стану з'єднань.

## Де задавати налаштування

`variables.tf` оголошує змінні, їхні типи, описи та значення за замовчуванням.
`terraform.tfvars` містить локальні налаштування й завантажується автоматично.
Його виключено з Git. Приклад налаштувань RDS: `terraform.tfvars.example`.

`aurora.tfvars.example` містить перевизначення для Aurora й НЕ завантажується автоматично.
Для його використання потрібно явно передати `-var-file`.
У робочому каталозі `terraform.tfvars` залишено в режимі звичайної RDS,
тому для керування поточним розгортанням Aurora використовується `-var-file=aurora.tfvars.example`.
До архіву включено лише приклади; локального terraform.tfvars і state у ньому немає.

## Як перевірити код

У PowerShell із каталогу `lesson-db-module`:

```powershell
terraform fmt -check -recursive
terraform validate
terraform test -no-color
```

Очікуваний результат:

- `fmt`: без виведення, код завершення 0.
- `validate`: `Success! The configuration is valid.`
- `test`: `Success! 20 passed, 0 failed.`

Усі тести використовують `mock_provider "aws"` і `command = plan`.
Реальні ресурси не створюються, облікові дані AWS для тестів не потрібні.
Перевіряються мережа, групи, дозволи, обидва типи БД, налаштування інстанса й кластера,
керований пароль, резервні копії, несумісні версії та некоректні налаштування.

Якщо залежності не встановлено або проєкт скопійовано до іншого каталогу:

```powershell
terraform init -backend=false
```

Потрібні Terraform >= 1.7 і < 2.0 та AWS provider 6.x.
На поточному комп'ютері: Terraform 1.17.2, provider 6.74.0.
Lock-файл містить локальну контрольну суму для Windows AMD64. Для іншої платформи
доповни його через `terraform providers lock -platform=<платформа>` за наявності доступу до Registry.

## Як перевірити реальні плани

Перевірка відповідності інфраструктури обраному режиму RDS:

```powershell
terraform plan -input=false
```

Для вже розгорнутої RDS очікується `No changes.` Якщо зараз розгорнуто Aurora,
ця команда запропонує зворотне перемикання на RDS; не застосовуй такий план без наміру змінити режим.
Для порожнього state звичайний режим передбачає створення 10 ресурсів.

Перевірка Aurora без зміни terraform.tfvars:

```powershell
terraform plan -input=false '-var-file=aurora.tfvars.example'
```

Лапки навколо аргументу потрібні для коректного передавання імені файлу в PowerShell.
Після розгортання Aurora очікується `No changes.`
На етапі перемикання з RDS було перевірено та застосовано такий план:

```text
Plan: 4 to add, 0 to change, 2 to destroy.
```

Створюються Aurora Cluster, writer, кластерна група параметрів і нова група
параметрів інстанса. Видаляються звичайна RDS і стара група параметрів PostgreSQL.
VPC, підмережі, Security Group і DB Subnet Group зберігаються.
Для порожнього state режим Aurora передбачає створення 12 ресурсів.

`plan` нічого не створює й не видаляє. `apply` виконує показані дії.
Перемикання не переносить дані. Навчальні налаштування використовують
`skip_final_snapshot=true`: видалення не створює фінального знімка.
Якщо потрібно зберегти дані, спочатку окремо налаштуй і застосуй політику фінального
знімка в режимі звичайної RDS або створи знімок до перемикання.

Збережені плани не входять до матеріалів для здачі. Після зміни коду, налаштувань або state
план потрібно побудувати заново.

Щоб після реального перемикання звичайний `terraform plan` не пропонував повернутися до RDS,
перенеси значення з `aurora.tfvars.example` до `terraform.tfvars` або послідовно
використовуй той самий аргумент `-var-file` для plan, apply і destroy.

## Налаштування Aurora з прикладу

```hcl
use_aurora             = true
engine                 = "postgres"
engine_version         = "16.13"
parameter_group_family = "aurora-postgresql16"
instance_class         = "db.t4g.medium"
backup_retention_period = 1
```

Кластер: `lesson-db-module-aurora`.
Інстанс: `lesson-db-module-aurora-writer`.
Єдиний інстанс автоматично отримує роль writer; reader-інстансів немає.
`db.t3.micro` із прикладу звичайної RDS для Aurora не підходить.

`allocated_storage` застосовується лише до звичайної RDS. Сховищем Aurora керує сервіс.
`multi_az` стосується резервного інстанса звичайної RDS й не додає репліки Aurora.
Один writer Aurora не означає наявності другого обчислювального інстанса для failover.
Мінімальний строк зберігання резервних копій Aurora - 1 день; значення 0 відхиляється під час планування.

Пароль в обох режимах генерується RDS і зберігається в Secrets Manager.
До Terraform передається username, але не пароль; в outputs повертається лише ARN секрету.
Після перемикання будуть новий секрет і нова адреса підключення.
RDS/Aurora та Secrets Manager спричиняють витрати після запуску.

## Перевірка розгорнутої Aurora

Команди нижче призначені для вже створеного кластера:

```powershell
terraform output
aws rds describe-db-clusters --db-cluster-identifier lesson-db-module-aurora --region us-west-2 --query "DBClusters[0].{Status:Status,Engine:Engine,Encrypted:StorageEncrypted,Members:DBClusterMembers[].{Id:DBInstanceIdentifier,Writer:IsClusterWriter}}" --output json
aws rds describe-db-instances --db-instance-identifier lesson-db-module-aurora-writer --region us-west-2 --query "DBInstances[0].{Status:DBInstanceStatus,Public:PubliclyAccessible,Class:DBInstanceClass}" --output table
terraform plan -input=false '-var-file=aurora.tfvars.example'
```

Очікується: кластер `available`, рушій `aurora-postgresql`, `Encrypted=true`,
один учасник із `Writer=true`; інстанс `available`, `Public=False`, клас `db.t4g.medium`.
Підсумковий plan має показувати `No changes.`

Для SQL-перевірки потрібен клієнт усередині VPC та його Security Group у
`allowed_security_group_ids`. Пряме підключення з домашнього комп'ютера не передбачено.
Доступ для SQL-перевірки потрібно підготувати окремо.

## Змінні кореневої конфігурації

| Змінна | Тип | За замовчуванням | Призначення |
| --- | --- | --- | --- |
| `aws_region` | string | `us-west-2` | Регіон AWS |
| `project_name` | string | `lesson-db-module` | Префікс імен і тег проєкту |
| `vpc_cidr` | string | `10.20.0.0/16` | IPv4 CIDR мережі, /16-/20 |
| `availability_zones` | list(string) | us-west-2a, us-west-2b | Дві різні зони в обраному регіоні |
| `use_aurora` | bool | false | RDS або Aurora з одним writer |
| `engine` | string | postgres | postgres або mysql |
| `parameter_group_family` | string | postgres16 | Сімейство рушія та версії |
| `engine_version` | string | 16 | Версія; для Aurora вкажи повну доступну версію |
| `instance_class` | string | db.t3.micro | Для Aurora з прикладу: db.t4g.medium |
| `allocated_storage` | number | 20 | gp3 диск RDS, ГіБ; не використовується Aurora |
| `db_name` | string | appdb | Ім'я створюваної бази даних |
| `username` | string | dbadmin | Головний користувач, пароль генерується сервісом |
| `multi_az` | bool | false | Резервний інстанс звичайної RDS |
| `backup_retention_period` | number | 1 | RDS: 0-35 днів, Aurora: 1-35 |
| `allowed_security_group_ids` | set(string) | [] | Клієнти в цій VPC, яким дозволено підключення |
| `db_parameters` | map(object) | {} | Перевизначення параметрів інстанса |
| `cluster_parameters` | map(object) | {} | Параметри кластера Aurora |
| `deletion_protection` | bool | false | Захист від видалення |
| `skip_final_snapshot` | bool | true | Пропустити фінальний знімок навчальної бази |
| `final_snapshot_identifier` | string або null | null | Унікальне ім'я знімка за skip_final_snapshot=false |

Базові параметри PostgreSQL: `max_connections=100`, `log_statement=ddl`, `work_mem=4096` КБ.
Для MySQL: `max_connections=100`, `slow_query_log=1`.
Це навчальні значення; їх потрібно добирати відповідно до навантаження та розміру інстанса.
Усі базові параметри застосовуються з `pending-reboot`.
Параметри кластерної групи Aurora за замовчуванням не перевизначаються.

Приклад перевизначення параметра:

```hcl
db_parameters = {
  max_connections = {
    value        = "150"
    apply_method = "pending-reboot"
  }
}
```

`apply_method` приймає immediate або pending-reboot (за замовчуванням).
Кластерні налаштування задаються так само в `cluster_parameters`.

## Сумісність налаштувань

| Режим | engine | parameter_group_family | engine_version |
| --- | --- | --- | --- |
| RDS PostgreSQL | postgres | postgres16 | 16 або повна мінорна версія |
| Aurora PostgreSQL | postgres | aurora-postgresql16 | 16.13 із перевіреного прикладу |
| RDS MySQL | mysql | mysql8.0 | 8.0 або повна мінорна версія |
| Aurora MySQL | mysql | aurora-mysql8.0 | Повна версія AWS виду 8.0.mysql_aurora.3.x.y |

Версію та клас потрібно перевіряти на доступність в обраному регіоні.
Реальні метадані перевірено для PostgreSQL; варіанти MySQL перевірено mock-тестами.

## Повторне використання та outputs

Приклад підключення обох модулів міститься в `main.tf`. Мінімальне підключення
модуля БД у проєкті з уже визначеним модулем VPC:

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

Для Aurora в цьому прикладі заміни `use_aurora` на true, сімейство на
`aurora-postgresql16`, версію на `16.13`, клас на `db.t4g.medium`.
За наявності готової VPC замість outputs module.vpc передай її ID та ID підмереж.
Для `modules/rds` в наявній мережі обов'язкові name, vpc_id і subnet_ids.
Підмережі мають належати зазначеній VPC та охоплювати щонайменше дві різні зони.

Спільні outputs: `vpc_id`, `private_subnet_ids`, `db_subnet_group_name`,
`db_security_group_id`, `db_parameter_group_name`, `cluster_parameter_group_name`.
Останній дорівнює null у режимі звичайної RDS.

Outputs підключення однакові для обох режимів: `db_identifier`, `db_address`
(DNS без порту), `db_endpoint` (DNS із портом), `db_port`, `db_name`,
`master_user_secret_arn`. В Aurora db_identifier - ідентифікатор кластера,
а адреса відповідає writer endpoint кластера. `writer_identifier` містить ID
writer-інстанса Aurora та дорівнює null для звичайної RDS.

Секрети, tfvars, state, `.terraform` і збережені плани виключено з Git.
Приклади `*.tfvars.example` і `.terraform.lock.hcl` зберігаємо в Git.
Backend поки локальний; перенесення state до S3 + DynamoDB зі структури завдання - окремий крок.

## Виконані перевірки

- Звичайну RDS створено користувачем; перевірено available, відсутність публічного доступу, шифрування та No changes.
- validate і 20 mock-тестів пройшли.
- До перемикання, з налаштуваннями звичайної RDS, plan після додавання коду Aurora: No changes.
- План перемикання на Aurora: 4 до створення, 0 змін, 2 до видалення; застосовано користувачем.
- Aurora Cluster: available, StorageEncrypted=true, один учасник з IsClusterWriter=true.
- Writer Aurora: available, PubliclyAccessible=false.
- Після запуску Aurora `terraform plan -var-file=aurora.tfvars.example`: No changes.
- AWS API підтвердив у us-west-2 Aurora PostgreSQL 16.13, сімейство aurora-postgresql16,
  клас db.t4g.medium і допустимість базових параметрів інстанса.

## Видалення навчальної інфраструктури

Для режиму Aurora використовуй той самий файл налаштувань:

```powershell
terraform destroy '-var-file=aurora.tfvars.example'
```

Видаляються всі ресурси цього state, включно з мережею та базою даних. Фінальний знімок
за налаштувань прикладу не зберігається. Перевірка SQL-підключення не входить
до підтверджених результатів цієї роботи.

## Склад матеріалів для здачі

Гілка Git: `lesson-db-module`.
ZIP містить вихідний Terraform-код, README, приклади змінних, lock-файл і тести.
До архіву не включено `.git`, `.terraform`, state, локальні `.tfvars`, секрети та плани.
Для нового розгортання з архіву спочатку виконай `terraform init -backend=false`,
потім обери один режим і перевір `terraform plan` із відповідними налаштуваннями.
Не використовуй розпакований архів як заміну робочому каталогу для керування вже
створеними ресурсами: state в архіві відсутній.

## Документація

- [Mock-тести Terraform](https://developer.hashicorp.com/terraform/language/tests/mocking)
- [Інстанс RDS](https://github.com/hashicorp/terraform-provider-aws/blob/v6.74.0/website/docs/r/db_instance.html.markdown)
- [Кластер Aurora](https://github.com/hashicorp/terraform-provider-aws/blob/v6.74.0/website/docs/r/rds_cluster.html.markdown)
- [Writer-інстанс Aurora](https://github.com/hashicorp/terraform-provider-aws/blob/v6.74.0/website/docs/r/rds_cluster_instance.html.markdown)
- [Керований пароль RDS](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-secrets-manager.html)
