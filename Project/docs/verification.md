# Перевірка публікації в ECR та міграцій Django

## Amazon ECR

Фрагмент журналу Kaniko зі збірки №1. Ідентифікатор облікового запису AWS приховано. Образ потрапив у ECR, але наступний етап запису тегу до GitHub завершився помилкою 403.

```text
INFO[0015] Pushing image to <account-id>.dkr.ecr.us-west-2.amazonaws.com/goit-final-ecr:11641d03b37e-1
INFO[0016] Pushed <account-id>.dkr.ecr.us-west-2.amazonaws.com/goit-final-ecr@sha256:eebcbaa2f935c2c19cc679454705a5d44d989e0f10f7c6ca85858bbfe080979e
```

Після виправлення дозволів GitHub збірка №2 завершилася успішно. Argo CD розгорнув образ із тегом `11641d03b37e-2`. Наведений вище digest стосується лише першої збірки.

## RDS PostgreSQL

Вивід команди `kubectl exec deployment/django-app -- python manage.py migrate --noinput` після розгортання збірки №2.

```text
Operations to perform:
  Apply all migrations: admin, auth, contenttypes, sessions
Running migrations:
  Applying contenttypes.0001_initial... OK
  Applying auth.0001_initial... OK
  Applying admin.0001_initial... OK
  Applying admin.0002_logentry_remove_auto_add... OK
  Applying admin.0003_logentry_add_action_flag_choices... OK
  Applying contenttypes.0002_remove_content_type_name... OK
  Applying auth.0002_alter_permission_name_max_length... OK
  Applying auth.0003_alter_user_email_max_length... OK
  Applying auth.0004_alter_user_username_opts... OK
  Applying auth.0005_alter_user_last_login_null... OK
  Applying auth.0006_require_contenttypes_0002... OK
  Applying auth.0007_alter_validators_add_error_messages... OK
  Applying auth.0008_alter_user_username_max_length... OK
  Applying auth.0009_alter_user_last_name_max_length... OK
  Applying auth.0010_alter_group_name_max_length... OK
  Applying auth.0011_update_proxy_permissions... OK
  Applying auth.0012_alter_user_first_name_max_length... OK
  Applying sessions.0001_initial... OK
```
