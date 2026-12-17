# Helm-чарт Django

Чарт перенесено з lesson-8-9. У цьому проєкті Jenkins змінює image.tag у
`lesson-db-module/charts/django-app/values.yaml` гілки `lesson-db-module`,
а Argo CD відстежує цю саму гілку та шлях.

URL ECR та параметри RDS/Aurora передаються з Terraform через Application.
Пароль читається з Kubernetes Secret `django-db`, ключ `password`.
Порядок створення Secret і запуску CI/CD описано в кореневому README.
