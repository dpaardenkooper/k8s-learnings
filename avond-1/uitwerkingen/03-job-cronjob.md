# Uitwerking lab 03: Job en CronJob

## Denkvraag: falende Job-pod en restartPolicy

- Een Job telt mislukte pods. Met `restartPolicy: Never` maakt de Job een **nieuwe pod** per poging, met `OnFailure` herstart hij de container in dezelfde pod. Na `backoffLimit` pogingen (standaard 6) is de Job `Failed`. Tussen pogingen zit een oplopende wachttijd (10 s, 20 s, 40 s, ...).
- Daarom wacht ons script eerst met `pg_isready`: zo faalt de Job niet als de database nog opstart.
- `restartPolicy: Always` is **niet toegestaan** in een Job. De API-server weigert hem, want een Job moet kunnen eindigen.

## Opdracht 2: seed.yaml

De complete versie staat in [`../webshop/35-seed-job.yaml`](../webshop/35-seed-job.yaml). De kern:

```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: seed
  namespace: webshop
spec:
  backoffLimit: 4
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
        - |
          until pg_isready -h db -U "$POSTGRES_USER"; do echo "wacht op database..."; sleep 2; done
          psql -h db -U "$POSTGRES_USER" -d "$POSTGRES_DB" -v ON_ERROR_STOP=1 -c "
            CREATE TABLE IF NOT EXISTS bestellingen (id serial PRIMARY KEY, product text NOT NULL, aantal int NOT NULL, besteld_op timestamptz NOT NULL DEFAULT now());
            INSERT INTO bestellingen (product, aantal) SELECT 'kubernetes-mok', 1 + (i % 3) FROM generate_series(1, 25) AS i;
            SELECT count(*) FROM bestellingen;"
```

## Opdracht 3: rapportage.yaml

Zie [`../webshop/40-cronjob.yaml`](../webshop/40-cronjob.yaml). Waar het vaak misgaat:

| Fout | Gevolg |
|---|---|
| `timeZone` of `concurrencyPolicy` onder `jobTemplate` gezet | `unknown field` bij `--dry-run=server` |
| Labels in `spec.jobTemplate.metadata` in plaats van `spec.jobTemplate.spec.template.metadata` | De Job heeft het label, de pod niet. In lab 06 mag de rapportage dan niet bij de database |
| `$POSTGRES_USER` tussen dubbele quotes op de command line van `kubectl create` | Je eigen shell vult hem in (leeg) in plaats van de container. Gebruik enkele quotes |

## Extra uitdaging

- Een Job is na het aanmaken grotendeels **immutable**: `kubectl apply` met een andere `template` faalt, en met dezelfde spec gebeurt er niets (hij is al klaar). Oplossing: `kubectl delete job seed` en opnieuw toepassen, of `generateName` gebruiken met `kubectl create`.
- `successfulJobsHistoryLimit: 3` en `failedJobsHistoryLimit: 1` bepalen hoeveel Jobs er bewaard blijven.
- `activeDeadlineSeconds: 30`: de Job wordt na 30 seconden beëindigd met reden `DeadlineExceeded`, ongeacht `backoffLimit`.
