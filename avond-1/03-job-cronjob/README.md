# Lab 03: Job en CronJob

| | |
|---|---|
| **Tijd** | 10 minuten |
| **Doel** | Je maakt de seed-Job die de database moet vullen, ziet hoe een Job omgaat met fouten, en maakt de nachtelijke rapportage als CronJob |
| **CKA-domein** | Workloads & Scheduling, Troubleshooting |
| **Startsituatie** | Deployments `api` en `frontend` in namespace `webshop`. Achterstand? `./setup.sh 03` |

> **Denkvraag vooraf**
> Een Deployment zorgt dat een pod *altijd* draait. Een Job zorgt dat een pod *één keer goed* afloopt. De database bestaat nog niet (die komt in lab 07). Wat gaat de seed-Job straks doen? Hoe vaak probeert hij het, en hoe ziet het eruit als hij opgeeft?

## Opdracht 1: Inloggegevens klaarzetten (1 min)

De Job en de CronJob halen de inloggegevens van de database uit een Secret. Die staat klaar in [`db-secret.yaml`](db-secret.yaml):

```bash
cd ~/k8s-learnings/avond-1/03-job-cronjob
kubectl apply -f db-secret.yaml
kubectl describe secret db
```

## Opdracht 2: Seed-Job (5 min)

Maak in namespace `webshop` een Job met de naam `seed` die:
- het image `postgres:16-alpine` gebruikt
- maximaal 2 keer opnieuw probeert (`backoffLimit: 2`)
- de omgevingsvariabelen uit de Secret `db` laadt (`envFrom`) en `PGPASSWORD` vult uit de sleutel `POSTGRES_PASSWORD` van die Secret
- op de pods de labels `app: webshop-seed` en `tier: batch` zet
- dit script uitvoert:

```sh
psql -h db -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT 1;"
```

Begin met een gegenereerde basis:

```bash
kubectl create job seed --image=postgres:16-alpine --dry-run=client -o yaml \
  -- sh -c 'psql -h db -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT 1;"' > seed.yaml
```

Vul `seed.yaml` aan, pas hem toe en kijk mee:

```bash
kubectl apply -f seed.yaml
kubectl get job,pods -l job-name=seed -w      # Ctrl+C na een minuut of twee
kubectl logs -l job-name=seed --tail=5
kubectl describe job seed                    # lees de Events en de Conditions
```

Vergelijk met je antwoord op de denkvraag: hoeveel pods zie je, hoe lang zit er tussen de pogingen, en welke reden staat er bij `Failed`?

Dat de Job faalt is hier dus de bedoeling. In lab 07 komt de database erbij en draai je de echte seed-Job, die de tabel `bestellingen` aanmaakt en vult ([`../webshop/35-seed-job.yaml`](../webshop/35-seed-job.yaml)).

## Opdracht 3: Rapportage als CronJob (4 min)

Maak een CronJob `rapportage` die elke nacht om 02:00 draait en het aantal bestellingen telt:

```bash
kubectl create cronjob rapportage --image=postgres:16-alpine --schedule="0 2 * * *" \
  --dry-run=client -o yaml \
  -- sh -c 'psql -h db -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT now(), count(*) FROM bestellingen;"' > rapportage.yaml
```

Vul aan:
- `concurrencyPolicy: Forbid` (nooit twee rapportages tegelijk)
- dezelfde `envFrom` en `PGPASSWORD` als bij de seed-Job
- labels `app: webshop-rapportage` en `tier: batch` op de pods (in de *jobTemplate*!)
- optioneel: `timeZone: "Europe/Amsterdam"`, anders is 02:00 in UTC

Je wilt niet tot 02:00 wachten. Start de CronJob nu handmatig:

```bash
kubectl apply -f rapportage.yaml
kubectl get cronjob rapportage
kubectl create job rapportage-test --from=cronjob/rapportage
kubectl get pods -l job-name=rapportage-test
```

Ook deze faalt nog, om dezelfde reden. Kijk in de logs of je die reden herkent.

<details>
<summary>Hint 1</summary>

`envFrom` en `env` staan in de container, op hetzelfde niveau als `image`. Zoek op kubernetes.io naar "Distribute Credentials Securely Using Secrets" voor een voorbeeld van `secretKeyRef`. `backoffLimit` staat direct onder `spec` van de Job.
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

- Probeer `restartPolicy: Always` in je Job. Wat zegt `kubectl apply --dry-run=server`? Waarom?
- Zet `restartPolicy: OnFailure` in plaats van `Never` en start de Job opnieuw (eerst `kubectl delete job seed`). Wat is het verschil in het aantal pods?
- Zet de schedule tijdelijk op `*/1 * * * *` en kijk met `kubectl get jobs -w` hoe er elke minuut een Job bij komt. Hoeveel blijven er bewaard, en welk veld bepaalt dat? Zet de CronJob daarna stil met `kubectl patch cronjob rapportage -p '{"spec":{"suspend":true}}'` en weer aan met `"suspend":false`.

[Uitwerking](../uitwerkingen/03-job-cronjob.md) (na de nabespreking)
