# Uitwerking lab 03: Job en CronJob

## Denkvraag: wat doet de seed-Job zonder database?

De pod faalt: `psql` kan de naam `db` niet vinden (`could not translate host name "db" to address`). Met `restartPolicy: Never` maakt de Job per poging een **nieuwe pod**. Met `backoffLimit: 2` komen er dus 3 pods (1 + 2 herkansingen), met een oplopende wachttijd ertussen (10 s, 20 s, ...). Daarna geeft de Job op: conditie `Failed` met reden **`BackoffLimitExceeded`**. De mislukte pods blijven staan, zodat je hun logs kunt lezen.

Zou de Secret `db` ontbreken, dan faalt de pod níet maar blijft hij hangen in `CreateContainerConfigError`. Dat telt niet als poging, dus de Job wacht dan eindeloos. Daarom zetten we de Secret eerst klaar.

## Opdracht 2: seed.yaml

```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: seed
  namespace: webshop
spec:
  backoffLimit: 2
  template:
    metadata:
      labels:
        app: webshop-seed
        tier: batch
    spec:
      restartPolicy: Never
      containers:
      - name: seed
        image: postgres:16-alpine
        envFrom:
        - secretRef:
            name: db
        env:
        - name: PGPASSWORD
          valueFrom:
            secretKeyRef:
              name: db
              key: POSTGRES_PASSWORD
        command: ["sh", "-c"]
        args:
        - psql -h db -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT 1;"
```

De echte seed-Job uit lab 07 ([`../webshop/35-seed-job.yaml`](../webshop/35-seed-job.yaml)) wacht eerst maximaal 30 seconden op de database en maakt dan de tabel `bestellingen` aan met 25 testbestellingen.

## Opdracht 3: rapportage.yaml

Zie [`../webshop/40-cronjob.yaml`](../webshop/40-cronjob.yaml). Waar het vaak misgaat:

| Fout | Gevolg |
|---|---|
| `timeZone` of `concurrencyPolicy` onder `jobTemplate` gezet | `unknown field` bij `--dry-run=server` |
| Labels in `spec.jobTemplate.metadata` in plaats van `spec.jobTemplate.spec.template.metadata` | De Job heeft het label, de pod niet. In lab 06 mag de rapportage dan niet bij de database |
| `$POSTGRES_USER` tussen dubbele quotes op de command line van `kubectl create` | Je eigen shell vult hem in (leeg) in plaats van de container. Gebruik enkele quotes |

## Extra uitdaging

- `restartPolicy: Always` is **niet toegestaan** in een Job: `Unsupported value: "Always"`. Een Job moet kunnen eindigen.
- Met `restartPolicy: OnFailure` blijft het bij **één pod**: de container wordt in dezelfde pod herstart. Je ziet het aantal `RESTARTS` oplopen in plaats van nieuwe pods.
- `successfulJobsHistoryLimit: 3` en `failedJobsHistoryLimit: 1` bepalen hoeveel Jobs er bewaard blijven.
- Een Job is na het aanmaken grotendeels **immutable**: `kubectl apply` met een andere template faalt. Verwijder hem en maak hem opnieuw.
