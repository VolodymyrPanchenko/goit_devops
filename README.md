# Django + PostgreSQL + Nginx (Docker Compose)

Сервіси: `web` (Django, мережевий аліас `django`), `db` (PostgreSQL 14), `nginx`.

## Запуск

```bash
docker compose up -d --build
docker compose exec web python manage.py migrate
```

Файл `.env` з навчальними (не робочими) паролями вже лежить у репозиторії, додатково нічого копіювати не потрібно.

## Перевірка

- http://localhost — через nginx
- http://localhost:8000 — напряму Django

## Зупинка

```bash
docker compose down        # зберегти дані БД
docker compose down -v     # видалити і том з БД
```
