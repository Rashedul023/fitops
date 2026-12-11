# Data generator

Creates realistic daily activity in PROD through the real API: sign-ups, membership
payments and class bookings. Runs as the Kubernetes CronJob `data-generator`
(hourly 09:00–18:00, Monday to Friday, Dhaka time). See runbook section 4.8.

Run once by hand inside PROD:

    kubectl -n fitops-prod create job --from=cronjob/data-generator gen-manual-$(date +%H%M)
