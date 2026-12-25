# Розгортання Django в Amazon EKS із CI/CD та моніторингом

**Володимир Панченко · GoIT · DevOps CI/CD · 25 грудня 2026 року**

[Гілка final-project](https://github.com/VolodymyrPanchenko/goit_devops/tree/final-project/Project) · [Розгортання та видалення](docs/infrastructure.md) · [Модуль бази даних](docs/rds.md)

Під час перевірки Jenkins зібрав образ Django та опублікував його в Amazon ECR. Argo CD отримав новий тег із GitHub і оновив застосунок у Kubernetes. Обидві репліки пройшли перевірку готовності. Під навантаженням HPA збільшив кількість реплік із двох до шести.

## Як перевірити проєкт

**Argo CD.** У завданні наведено `svc/argocd-server`. У цьому кластері Helm створив сервіс `svc/argo-cd-argocd-server`. Для доступу з локального комп’ютера запустіть команду й відкрийте [Argo CD](https://localhost:18081).

```powershell
kubectl -n argocd port-forward svc/argo-cd-argocd-server 18081:443
```

**Структура репозиторію.** Jenkins читає [Project/Jenkinsfile](Jenkinsfile) за шляхом, указаним у [конфігурації завдання](modules/jenkins/values.yaml). Каталог [Project/django](django) містить Dockerfile, Compose і manage.py, а [playground](django/playground) — пакет налаштувань Django. Kaniko використовує каталог `Project/django` як контекст збірки.

**База даних.** На обох етапах використовуйте `terraform.tfvars.example` для RDS PostgreSQL. Другим файлом передавайте спочатку `infrastructure.tfvars.example`, а на етапі встановлення сервісів — `ci-cd.tfvars.example`. Перехід на Aurora замінює базу без автоматичного перенесення даних.

## Архітектура

```mermaid
flowchart TD
    Git[GitHub final-project] -->|Код| CI[Jenkins і Kaniko]
    CI -->|Образ| ECR[Amazon ECR]
    CI -->|Новий тег у values.yaml| Git
    Git -->|Helm-чарт| CD[Argo CD]
    subgraph EKS[Amazon EKS]
        CI
        CD
        CD -->|Синхронізація| App[Django]
        MS[Metrics Server] --> HPA[HPA]
        HPA -->|Кількість реплік| App
        K[Метрики вузлів і Pod] --> P[Prometheus]
        P --> G[Grafana]
    end
    ECR -->|Завантаження образу| App
    App --> DB[(RDS PostgreSQL)]
    SM[Secrets Manager] -->|Скрипт синхронізації| S[Kubernetes Secret]
    S --> App
```

| Компонент | Конфігурація під час перевірки |
|---|---|
| Terraform | Окремий локальний стан для bootstrap. Основний стан у S3 із шифруванням, версіонуванням і блокуванням через DynamoDB |
| VPC | us-west-2, дві зони доступності, дві публічні та дві приватні підмережі, один NAT Gateway |
| EKS | Kubernetes 1.37, два вузли t3.medium у приватних підмережах, EBS CSI для сховища Jenkins |
| Безпека | IAM-ролі для сервісних облікових записів Jenkins Agent та EBS CSI. RDS приймає підключення від групи безпеки EKS на порту 5432 |
| База даних | Приватний екземпляр RDS PostgreSQL 16, db.t3.micro, 20 GiB gp3, база appdb. Усі 18 міграцій Django виконано успішно |
| Доступ | Django, Jenkins, Argo CD та Grafana доступні через port-forward. Для Django використано ClusterIP |

## Результати перевірки

### 1. Jenkins та Amazon ECR

Збірка `django-ci #2` завершилася зі статусом **SUCCESS**. Kaniko опублікував образ із тегом `11641d03b37e-2`. Jenkins оновив `image.tag` у [коміті 8a982a9](https://github.com/VolodymyrPanchenko/goit_devops/commit/8a982a90858bf275655f2ae07d8b370f50013f57).

![Завершення збірки та запис нового тегу до GitHub](docs/screenshots/01-jenkins-success.jpg)

### 2. Автоматичне розгортання через Argo CD

Argo CD синхронізував ту саму ревізію `8a982a9`. Статуси **Synced** і **Healthy** та дві готові репліки підтверджують успішне оновлення.

![Дерево ресурсів Django в Argo CD](docs/screenshots/02-argocd-healthy.jpg)

### 3. Prometheus і Grafana

На панелі **Kubernetes / Compute Resources / Cluster** видно використання CPU й пам’яті за просторами імен. На момент знімка кластер використовував 6,45% CPU та 50,6% пам’яті.

![Використання ресурсів кластера за годину](docs/screenshots/03-grafana-cluster.jpg)

### 4. Горизонтальне масштабування

Генератор BusyBox надсилав HTTP-запити до `/admin/login/`. За цільового завантаження CPU 70% кількість реплік змінювалася так:

| CPU відносно запиту | 7% | 93% | 315% | 222% | 130% |
|---|---:|---:|---:|---:|---:|
| Репліки за даними HPA | 2 | 2 | 3 | 6 | 6 |

Відсоток обчислюється відносно запиту CPU контейнера (100m), тому може перевищувати 100%. HPA досяг встановленої межі в шість реплік.

![Зростання кількості реплік із двох до шести](docs/screenshots/04-hpa.webp)

### 5. Перевірка сервісів, образу та міграцій

[Результати перевірки](docs/verification.md) містять вивід команд для Jenkins, Argo CD і моніторингу, тег і digest розгорнутого образу зі збірки №2 в ECR та журнал 18 міграцій Django. Команди для повторної перевірки наведено нижче.

```powershell
kubectl get all -n jenkins
kubectl get all -n argocd
kubectl get all -n monitoring
aws ecr describe-images --region us-west-2 --repository-name goit-final-ecr --image-ids imageTag=11641d03b37e-2 --query 'imageDetails[].{Tags:imageTags,Pushed:imagePushedAt,Digest:imageDigest}' --output table
kubectl -n default exec deployment/django-app -- python manage.py showmigrations --list
```

## Як відтворити

Команди для PowerShell, налаштування Jenkins, перевірка метрик і порядок видалення ресурсів наведені в [інструкції](docs/infrastructure.md). Збірка запускається вручну, подальша синхронізація автоматична.

Для локального запуску з каталогу `Project` виконайте `docker compose -f django/docker-compose.yaml up -d --build`. Після міграцій відкрийте [сторінку входу Django](http://localhost:8000/admin/login/). Зупинка — `docker compose -f django/docker-compose.yaml down`.

**Межі навчального середовища.** У Django ввімкнено DEBUG, використано сервер розробки, тестовий резервний SECRET_KEY та широке значення ALLOWED_HOSTS. Не відкривайте застосунок для загального доступу. Публічний endpoint API EKS не обмежено за CIDR. Для тривалого використання слід обмежити доступ, оновити залежності й налаштувати ротацію секретів.
