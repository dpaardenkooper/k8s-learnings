# Lab 03: Job en CronJob

| | |
|---|---|
| **Tijd** | 10 minuten |
| **Doel** | Je vult de database met een eenmalige Job en maakt de nachtelijke rapportage als CronJob |
| **CKA-domein** | Workloads & Scheduling |
| **Startsituatie** | Deployments `api` en `frontend` in namespace `webshop`. Achterstand? `./setup.sh 03` |

> **Denkvraag vooraf**
> Een Deployment zorgt dat een pod *altijd* draait. Een Job zorgt dat een pod *één keer goed* afloopt. Wat gebeurt er met een Job-pod die faalt omdat de database nog niet klaar is? En wat als je in een Job `restartPolicy: Always` zet?

## Opdracht 1: Database starten (1 min)

De database staat klaar in [`db.yaml`](db.yaml). Let op: deze versie bewaart data in een `emptyDir`. In lab 07 ontdek je waarom dat geen goed idee is.

```bash
cd ~/k8s-learnings/avond-1/03-job-cronjob
kubectl apply -f db.yaml
kubectl get pods -l app=webshop-db -w     # Ctrl+C als hij Running en 1/1 is
```

## Opdracht 2: Seed-Job (4 min)

Maak in namespace `webshop` een Job met de naam `seed` die:
- het image `postgres:16-alpine` gebruikt
- de omgevingsvariabelen uit de Secret `db` laadt (`envFrom`) en `PGPASSWORD` vult uit de sleutel `POSTGRES_PASSWORD` van die Secret
- op de pods de labels `app: webshop-seed` en `tier: batch` zet
- het volgende script uitvoert:

```sh
until pg_isready -h db -U "$POSTGRES_USER"; do echo "wacht op database..."; sleep 2; done
psql -h db -U "$POSTGRES_USER" -d "$POSTGRES_DB" -v ON_ERROR_STOP=1 -c "
  CREATE TABLE IF NOT EXISTS bestellingen (id serial PRIMARY KEY, product text NOT NULL, aantal int NOT NULL, besteld_op timestamptz NOT NULL DEFAULT now());
  INSERT INTO bestellingen (product, aantal) SELECT 'kubernetes-mok', 1 + (i % 3) FROM generate_series(1, 25) AS i;
  SELECT count(*) FROM bestellingen;"
```

Begin met:

```bash
kubectl create job seed --image=postgres:16-alpine --dry-run=client -o yaml -- sh -c 'echo vervang mij' > seed.yaml
```

Pas `seed.yaml` aan, pas hem toe en volg wat er gebeurt:

```bash
kubectl apply -f seed.yaml
kubectl get job,pods -l job-name=seed
kubectl logs job/seed
```

## Opdracht 3: Rapportage als CronJob (4 min)

Maak een CronJob `rapportage` die elke nacht om 02:00 Nederlandse tijd draait en het aantal bestellingen telt:

```bash
kubectl create cronjob rapportage --image=postgres:16-alpine --schedule="0 2 * * *" \
  --dry-run=client -o yaml -- sh -c 'psql -h db -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT now(), count(*) FROM bestellingen;"' > rapportage.yaml
```

Vul aan:
- `timeZone: "Europe/Amsterdam"` en `concurrencyPolicy: Forbid`
- dezelfde `envFrom` en `PGPASSWORD` als bij de seed-Job
- labels `app: webshop-rapportage` en `tier: batch` op de pods (in de *jobTemplate*!)

Je wilt niet tot 02:00 wachten. Start de CronJob nu handmatig:

```bash
kubectl apply -f rapportage.yaml
kubectl create job rapportage-test --from=cronjob/rapportage
kubectl logs job/rapportage-test
```

<details>
<summary>Hint 1</summary>

`envFrom` en `env` staan in de container, op hetzelfde niveau als `image`. Zoek op kubernetes.io naar "Distribute Credentials Securely Using Secrets" voor een voorbeeld van `secretKeyRef`.
</details>

<details>
<summary>Hint 2</summary>

Bij een CronJob zit de pod-template twee lagen dieper dan bij een Job: `spec.jobTemplate.spec.template`. Labels voor de pods horen in `spec.jobTemplate.spec.template.metadata.labels`. `timeZone` en `concurrencyPolicy` staan direct onder `spec`.
</details>

<details>
<summary>Hint 3</summary>

Kijk naar [`../webshop/35-seed-job.yaml`](../webshop/35-seed-job.yaml) en [`../webshop/40-cronjob.yaml`](../webshop/40-cronjob.yaml). Die zijn de eindstand.
</details>

## Controle

```bash
cd ~/k8s-learnings/avond-1 && ./check.sh 03
```

## Extra uitdaging

- Wat gebeurt er als je de seed-Job nog een keer wilt draaien met `kubectl apply -f seed.yaml`? Waarom? Hoe los je dat op?
- Zet de schedule tijdelijk op `*/1 * * * *` en kijk met `kubectl get jobs -w` hoe er elke minuut een Job bij komt. Hoeveel blijven er bewaard, en welk veld bepaalt dat? Zet de CronJob daarna stil met `kubectl patch cronjob rapportage -p '{"spec":{"suspend":true}}'`.
- Voeg `activeDeadlineSeconds: 30` toe aan een Job waarvan de database onbereikbaar is (`-h bestaat-niet`). Wat zie je in `kubectl describe job`?

[Uitwerking](../uitwerkingen/03-job-cronjob.md) (na de nabespreking)
