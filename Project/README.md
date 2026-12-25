# Універсальний Terraform-модуль `rds`

Модуль `modules/rds` розгортає звичайну RDS або Aurora залежно від `use_aurora`.
Підтримує PostgreSQL і MySQL, автоматично створює мережеві групи та групи параметрів.
Модуль можна повторно використовувати в різних проєктах, передаючи ID наявної VPC і підмереж.

- `use_aurora = false` - один інстанс RDS.
- `use_aurora = true` - Aurora Cluster з одним writer-інстансом.

## Що створюється

| Ресурс або налаштування | RDS | Aurora |
| --- | --- | --- |
| DB Subnet Group | Приватні підмережі БД | Приватні підмережі кластера |
| Security Group | Доступ лише від зазначених клієнтів | Доступ лише від зазначених клієнтів |
| DB Parameter Group | Для інстанса RDS | Для writer-інстанса |
| DB Cluster Parameter Group | Не створюється | Окрема група параметрів кластера |
| Інстанс БД | Один `aws_db_instance` | Один `aws_rds_cluster_instance` |
| Кластер | Не створюється | Один `aws_rds_cluster` |
| Базові параметри PostgreSQL | `max_connections=100`, `log_statement=ddl`, `work_mem=4096` КБ | Ті самі базові параметри в групі інстанса |
| Базові параметри MySQL | `max_connections=100`, `slow_query_log=1` | Ті самі базові параметри в групі інстанса |

Кластерна група Aurora за замовчуванням не перевизначає параметри рушія.
Базові налаштування можна змінити через `db_parameters`, кластерні - через `cluster_parameters`.
Значення параметрів потрібно добирати відповідно до навантаження й розміру інстанса.

## Приклад використання

Звичайна RDS PostgreSQL у наявній мережі:

```hcl
module "rds" {
  source = "./modules/rds"

  name                   = "example-db"
  vpc_id                 = "vpc-replace-with-existing-id"
  subnet_ids             = ["subnet-private-a", "subnet-private-b"]
  use_aurora             = false
  engine                 = "postgres"
  engine_version         = "16"
  parameter_group_family = "postgres16"
  instance_class         = "db.t3.micro"

  # Необов'язково: Security Group клієнта в цій самій VPC.
  # allowed_security_group_ids = { app = "sg-client" }
}
```

Заміни ID мережі й підмереж на свої. Для Aurora PostgreSQL зміни ці значення:

```hcl
use_aurora             = true
engine_version         = "16.13"
parameter_group_family = "aurora-postgresql16"
instance_class         = "db.t4g.medium"
```

`engine` залишається `postgres`. Підмережі мають належати зазначеній VPC
та охоплювати щонайменше дві різні зони доступності.

## Усі змінні модуля

Таблиця відповідає `modules/rds/variables.tf`.

| Змінна | Тип | За замовчуванням | Пояснення |
| --- | --- | --- | --- |
| `name` | string | Обов'язкова | Унікальний префікс імен БД та її груп, наприклад `example-db` |
| `vpc_id` | string | Обов'язкова | ID наявної VPC, у якій створюється Security Group БД |
| `subnet_ids` | list(string) | Обов'язкова | ID приватних підмереж цієї VPC щонайменше у двох різних зонах |
| `use_aurora` | bool | false | false: RDS; true: Aurora з одним writer |
| `engine` | string | postgres | Рушій: postgres або mysql; інші значення відхиляються |
| `parameter_group_family` | string | postgres16 | Сімейство, що відповідає рушію, версії та режиму RDS/Aurora |
| `allowed_security_group_ids` | map(string) | {} | Мапа клієнтів `{ app = "sg-..." }`; ключі мають бути відомі під час plan |
| `db_parameters` | map(object) | {} | Перевизначення базових параметрів інстанса |
| `cluster_parameters` | map(object) | {} | Параметри кластера Aurora; не використовуються звичайною RDS |
| `engine_version` | string | 16 | Версія рушія; RDS допускає префікс, для Aurora вкажи повну доступну версію |
| `instance_class` | string | db.t3.micro | Клас RDS або writer Aurora; приклад Aurora використовує db.t4g.medium |
| `allocated_storage` | number | 20 | Зашифрований gp3 диск RDS у ГіБ; Aurora керує сховищем самостійно |
| `db_name` | string | appdb | Ім'я початкової бази даних |
| `username` | string | dbadmin | Головний користувач; пароль генерує RDS і зберігає в Secrets Manager |
| `multi_az` | bool | false | Резервний інстанс звичайної RDS в іншій зоні; не додає репліки Aurora |
| `backup_retention_period` | number | 1 | Строк зберігання резервних копій: RDS 0-35, Aurora 1-35 днів |
| `deletion_protection` | bool | false | Захист від видалення; для видалення потрібно спочатку вимкнути й застосувати зміну |
| `skip_final_snapshot` | bool | true | Пропустити фінальний знімок під час видалення навчальної БД |
| `final_snapshot_identifier` | string або null | null | Унікальне ім'я фінального знімка; потрібне за skip_final_snapshot=false |

Елементи `db_parameters` і `cluster_parameters` мають тип
`object({ value = string, apply_method = optional(string, "pending-reboot") })`.
Наприклад:

```hcl
db_parameters = {
  max_connections = {
    value        = "150"
    apply_method = "pending-reboot"
  }
}
```

`apply_method` приймає immediate або pending-reboot. Статичні параметри потребують pending-reboot.
Порожня `allowed_security_group_ids` закриває вхідний доступ.
Порт визначається рушієм: PostgreSQL 5432, MySQL 3306.

## Як змінити тип БД, рушій, версію та клас

Змінюй узгоджено `use_aurora`, `engine`, `engine_version`, `parameter_group_family`
та `instance_class`:

| Варіант | use_aurora | engine | parameter_group_family | engine_version | Приклад класу |
| --- | --- | --- | --- | --- | --- |
| RDS PostgreSQL | false | postgres | postgres16 | 16 або доступна повна мінорна версія | db.t3.micro |
| Aurora PostgreSQL | true | postgres | aurora-postgresql16 | 16.13 | db.t4g.medium |
| RDS MySQL | false | mysql | mysql8.0 | 8.0 або доступна повна мінорна версія | db.t3.micro |
| Aurora MySQL | true | mysql | aurora-mysql8.0 | Повна версія AWS виду 8.0.mysql_aurora.3.x.y | db.t4g.medium |

Доступність конкретної версії й класу залежить від регіону.
У разі зміни рушія узгодь і власні `db_parameters`: параметри PostgreSQL не застосовуються до MySQL.
Перемикання RDS/Aurora замінює ресурси БД і **не переносить дані**.
Перед apply завжди переглядай plan.

## Запуск і видалення лише БД

Самостійний сценарій розташований у `examples/database-only`.
Він використовує наявну VPC й окремий локальний state та не створює EKS або CI/CD.
Потрібні Terraform >= 1.5, AWS CLI та налаштовані облікові дані AWS.

Із кореня `lesson-db-module`:

```powershell
cd examples/database-only
Copy-Item terraform.tfvars.example terraform.tfvars
```

У `terraform.tfvars` задай справжні `vpc_id` і `subnet_ids`, унікальне ім'я БД
та параметри потрібного режиму. Не перезаписуй наявний файл своїх налаштувань.

```powershell
terraform init
terraform fmt -check -recursive
terraform validate
terraform plan
terraform apply
terraform output
```

Для RDS за порожнього state і без клієнтських правил очікується 4 ресурси до створення,
для Aurora - 6. Після успішного запуску повторний `terraform plan` має показувати `No changes`.
База приватна: для SQL-підключення потрібен клієнт із доступом до VPC
та дозволена Security Group. Докладніше - [інструкція окремого запуску](examples/database-only/README.md).

**RDS/Aurora та Secrets Manager оплачуються після запуску.** Після перевірки видали навчальні ресурси
з того самого каталогу й з тими самими налаштуваннями:

```powershell
terraform destroy
```

За замовчуванням `skip_final_snapshot=true`: фінальний знімок не зберігається.
Для збереження даних додай у блок `module "rds"` файлу
`examples/database-only/main.tf` параметри `skip_final_snapshot = false`
і `final_snapshot_identifier` з унікальним ім'ям знімка та виконай
`terraform apply` **до видалення**. Саме додавання цих значень у `terraform.tfvars`
прикладу не працює: відповідні змінні в ньому не оголошено.
State і локальні `.tfvars` не слід зберігати в Git.

## Вихідні значення

Модуль повертає `db_identifier`, `address`, `endpoint`, `port`, `db_name`,
`master_user_secret_arn`, `writer_identifier`, `db_subnet_group_name`,
`security_group_id`, `db_parameter_group_name`, `cluster_parameter_group_name`.
У режимі Aurora адреса відповідає writer endpoint кластера; `writer_identifier`
і кластерна група параметрів дорівнюють null у режимі звичайної RDS.
Пароль не виводиться; `master_user_secret_arn` містить лише ARN секрету.

## Решта проєкту

Модулі VPC, ECR, EKS, Jenkins, Argo CD, bootstrap S3/DynamoDB і Helm-чарт Django
збережено як основу для наступних завдань та фінального проєкту.
Коренева конфігурація призначена для повної інфраструктури; її запуск описано окремо
в [docs/infrastructure.md](docs/infrastructure.md).
