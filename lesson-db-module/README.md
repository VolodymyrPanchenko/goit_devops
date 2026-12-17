# Terraform-модуль RDS / Aurora

Модуль `modules/rds` створює один із двох варіантів бази даних:

- `use_aurora = false` - звичайний інстанс RDS PostgreSQL або MySQL;
- `use_aurora = true` - Aurora Cluster з одним writer-інстансом.

В обох режимах створюються DB Subnet Group, Security Group і DB Parameter Group.
Для Aurora додатково створюється DB Cluster Parameter Group.

## Структура

```text
lesson-db-module/
├── main.tf                  # Підключення модулів
├── providers.tf             # Налаштування AWS provider
├── versions.tf              # Версії Terraform і provider
├── variables.tf             # Змінні проєкту
├── outputs.tf               # Вихідні значення
├── terraform.tfvars.example # Приклад RDS
├── aurora.tfvars.example    # Приклад Aurora
└── modules/
    ├── vpc/
    │   ├── vpc.tf           # VPC, підмережі й Internet Gateway
    │   ├── routes.tf        # Приватна та публічна маршрутизація
    │   ├── variables.tf
    │   ├── outputs.tf
    │   └── versions.tf
    └── rds/
        ├── rds.tf           # Звичайна RDS
        ├── aurora.tf        # Aurora Cluster і writer
        ├── shared.tf        # Спільні групи
        ├── variables.tf     # Змінні модуля
        ├── outputs.tf       # Вихідні значення модуля
        └── versions.tf      # Залежність від AWS provider
```

Потрібні Terraform >= 1.5 і < 2.0 та налаштовані облікові дані AWS.
Приклади використовують регіон `us-west-2`. Провайдер зафіксовано lock-файлом;
поточна версія AWS provider - 6.74.0. Lock-файл містить контрольні суми
для Windows AMD64, Linux AMD64/ARM64 і macOS AMD64/ARM64.

## Приклад використання

У `main.tf` показано підключення модулів VPC і RDS. Для готової мережі модуль БД
можна підключити так, замінивши ID на значення своєї VPC і приватних підмереж:

```hcl
module "rds" {
  source = "./modules/rds"

  name                   = "example-db"
  vpc_id                 = "vpc-0123456789abcdef0"
  subnet_ids             = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  use_aurora             = false
  engine                 = "postgres"
  engine_version         = "16"
  parameter_group_family = "postgres16"
  instance_class         = "db.t3.micro"
}
```

Для Aurora PostgreSQL зміни ці параметри:

```hcl
use_aurora             = true
engine                 = "postgres"
engine_version         = "16.13"
parameter_group_family = "aurora-postgresql16"
instance_class         = "db.t4g.medium"
```

У разі зміни рушія узгодь версію, сімейство параметрів і клас інстанса:

| Варіант | engine | parameter_group_family | engine_version |
| --- | --- | --- | --- |
| RDS PostgreSQL | postgres | postgres16 | 16 або повна мінорна версія |
| Aurora PostgreSQL | postgres | aurora-postgresql16 | 16.13 |
| RDS MySQL | mysql | mysql8.0 | 8.0 або повна мінорна версія |
| Aurora MySQL | mysql | aurora-mysql8.0 | Повна версія AWS виду 8.0.mysql_aurora.3.x.y |

Доступність версії та класу залежить від регіону. Для Aurora потрібен підтримуваний
клас, наприклад `db.t4g.medium`; `db.t3.micro` з прикладу RDS не підходить.
Для `engine` залишено просту перевірку: дозволені лише `postgres` і `mysql`.

## Змінні

Значення для кореневої конфігурації задаються в `terraform.tfvars` або через `-var-file`.
Типи, описи та значення за замовчуванням оголошено у `variables.tf`.

| Змінна | Тип | За замовчуванням | Призначення |
| --- | --- | --- | --- |
| `aws_region` | string | us-west-2 | Регіон AWS |
| `project_name` | string | lesson-db-module | Префікс імен і тег проєкту |
| `vpc_cidr` | string | 10.20.0.0/16 | CIDR мережі; приклад розраховано на /16-/20 |
| `availability_zones` | list(string) | us-west-2a, us-west-2b | Дві різні зони в обраному регіоні |
| `use_aurora` | bool | false | Вибір RDS або Aurora |
| `engine` | string | postgres | Рушій: postgres або mysql |
| `parameter_group_family` | string | postgres16 | Сімейство параметрів рушія |
| `engine_version` | string | 16 | Версія; для Aurora вказується повна версія |
| `instance_class` | string | db.t3.micro | Клас інстанса RDS або writer Aurora |
| `allocated_storage` | number | 20 | Розмір gp3 диска RDS у ГіБ; Aurora не використовує |
| `db_name` | string | appdb | Ім'я бази даних |
| `username` | string | dbadmin | Головний користувач |
| `multi_az` | bool | false | Резервний інстанс звичайної RDS |
| `backup_retention_period` | number | 1 | Строк зберігання копій: RDS 0-35, Aurora 1-35 днів |
| `allowed_security_group_ids` | set(string) | [] | Security Group клієнтів, яким дозволено підключення |
| `db_parameters` | map(object) | {} | Перевизначення параметрів інстанса |
| `cluster_parameters` | map(object) | {} | Параметри кластера Aurora |
| `deletion_protection` | bool | false | Захист від видалення |
| `skip_final_snapshot` | bool | true | Пропустити фінальний знімок під час видалення |
| `final_snapshot_identifier` | string або null | null | Ім'я знімка; потрібне за skip_final_snapshot=false |

Для повторного використання `modules/rds` обов'язкові `name`, `vpc_id` і `subnet_ids`.
Підмережі мають належати цій VPC та охоплювати щонайменше дві різні зони.

Базові параметри PostgreSQL: `max_connections=100`, `log_statement=ddl`, `work_mem=4096` КБ.
Для MySQL: `max_connections=100`, `slow_query_log=1`.
Їх можна перевизначити через `db_parameters`:

```hcl
db_parameters = {
  max_connections = {
    value        = "150"
    apply_method = "pending-reboot"
  }
}
```

`apply_method` - immediate або pending-reboot (за замовчуванням).
Кластерні параметри Aurora задаються так само в `cluster_parameters`;
за замовчуванням кластерна група не перевизначає налаштування рушія.

## Запуск і перевірка

Для звичайної RDS:

```powershell
terraform init -backend=false
terraform fmt -check -recursive
terraform validate
terraform plan '-var-file=terraform.tfvars.example'
terraform apply '-var-file=terraform.tfvars.example'
```

Для Aurora використовуй інший файл:

```powershell
terraform plan '-var-file=aurora.tfvars.example'
terraform apply '-var-file=aurora.tfvars.example'
```

Після запуску повторний plan із тим самим файлом має показати `No changes`.
Адресу та інші значення можна переглянути командою `terraform output`.
Зміна `use_aurora` замінює базу даних, але не переносить дані між RDS і Aurora.
За навчальних налаштувань `skip_final_snapshot=true` фінальний знімок не зберігається.

## Мережа та облікові дані

Модуль VPC створює дві приватні та дві публічні підмережі, Internet Gateway
і окремі таблиці маршрутизації. За замовчуванням приватні підмережі мають CIDR
`10.20.0.0/24` і `10.20.1.0/24`, публічні - `10.20.2.0/24` і `10.20.3.0/24`.
Лише публічна таблиця має маршрут `0.0.0.0/0` через Internet Gateway.
NAT Gateway не створюється. База залишається в приватних підмережах із
`publicly_accessible=false`; додавання публічної частини мережі не відкриває доступ до БД.
Security Group дозволяє доступ лише від груп із `allowed_security_group_ids`:
порт 5432 для PostgreSQL або 3306 для MySQL. Порожній список закриває вхідний доступ.
Для SQL-підключення потрібен клієнт усередині VPC або окремо налаштований шлях до неї.

Пароль генерує RDS і зберігає в Secrets Manager. У коді пароля немає;
в outputs повертається ARN секрету. Сховище бази зашифровано.
Сервіси RDS/Aurora та Secrets Manager оплачуються після запуску.

State зберігається локально. Локальні `.tfvars`, state, `.terraform` і плани виключено з Git.

## Вихідні значення

Спільні: `vpc_id`, `private_subnet_ids`, `public_subnet_ids`, `db_subnet_group_name`, `db_security_group_id`,
`db_parameter_group_name`, `cluster_parameter_group_name` (null для RDS).

Підключення: `db_identifier`, `db_address`, `db_endpoint`, `db_port`, `db_name`,
`master_user_secret_arn`. Для Aurora використовується writer endpoint кластера;
`writer_identifier` містить ID writer-інстанса та дорівнює null для RDS.

## Видалення

Використовуй той самий файл налаштувань, з яким створено інфраструктуру:

```powershell
terraform destroy '-var-file=aurora.tfvars.example'
```

Для RDS заміни файл на `terraform.tfvars.example`. Команда видаляє також створену мережу.
