# Uitwerking lab 03: Secrets, Job en CronJob

# Deel A: Secrets (Lab 1.3)

## Denkvraag: is het wachtwoord nog geheim na `kubectl get secret db -o yaml`?

**Nee.** De waarden staan onder `data` in **base64**. Dat is een codering, geen versleuteling: `echo dHJhaW5pbmctb25seS0xMjM= | base64 -d` geeft direct `training-only-123`. Wie een Secret mag *lezen* (`get`), kent dus het wachtwoord.

Wat een Secret wél oplevert ten opzichte van een ConfigMap of een waarde in je Deployment:
- `kubectl describe` toont de waarden niet, en ze staan niet in je image of in de Deployment-YAML
- je kunt met RBAC apart regelen wie Secrets mag lezen (avond 4)
- je kunt etcd laten versleutelen (*encryption at rest*); op AKS gebeurt dat standaard op schijfniveau, en met KMS kun je een eigen sleutel gebruiken
- in productie haal je ze liefst uit een kluis, bijvoorbeeld Azure Key Vault met de Secrets Store CSI Driver of External Secrets Operator

## Oplossing

```bash
kubectl create secret generic db \
  --from-literal=POSTGRES_USER=webshop \
  --from-literal=POSTGRES_PASSWORD=training-only-123 \
  --from-literal=POSTGRES_DB=webshop

kubectl create secret generic api-token --from-literal=token=s3cr3t-abc123
kubectl get secret api-token -o jsonpath='{.data.token}' | base64 -d        # s3cr3t-abc123

openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout tls.key -out tls.crt -subj "/CN=shop.example.nl"
kubectl create secret tls webshop-tls --cert=tls.crt --key=tls.key       # type kubernetes.io/tls, sleutels tls.crt en tls.key

kubectl set env deployment/api --from=secret/api-token --prefix=API_
kubectl exec deploy/api -- printenv API_TOKEN                             # s3cr3t-abc123
```

`kubectl set env` zet in de Deployment:

```yaml
        env:
        - name: API_TOKEN
          valueFrom:
            secretKeyRef:
              name: api-token
              key: token
```

## Denkvraag: waarom een nieuwe rollout, en wat als de Secret verandert?

`set env` wijzigt de **pod-template**. Elke wijziging in de template betekent een nieuwe ReplicaSet en dus een rollout (zie `kubectl rollout history deployment/api`).

Omgevingsvariabelen worden alleen bij het **starten** van de container ingevuld. Pas je de Secret later aan, dan houden draaiende pods de oude waarde tot je ze herstart (`kubectl rollout restart deployment/api`). Een Secret die als **volume** is gemount, wordt wel na ongeveer een minuut bijgewerkt (behalve met `subPath`).

## Veelgemaakte fouten

| Fout | Gevolg |
|---|---|
| Secret in een andere namespace dan de pod | Pod blijft hangen in `CreateContainerConfigError`: `secret "db" not found`. Secrets zijn per namespace |
| Waarde met `echo` gecodeerd zonder `-n` (`echo wachtwoord \| base64`) | Er zit een newline achter het wachtwoord en inloggen faalt. Gebruik `--from-literal` of `echo -n` |
| `tls.key` en `tls.crt` laten staan of in Git zetten | De private key lekt. Na het aanmaken van de Secret verwijderen |
| `kubectl create secret` nogmaals uitvoeren om te wijzigen | `already exists`. Gebruik `--dry-run=client -o yaml \| kubectl apply -f -` |

## Extra uitdaging: HTTPS op de Gateway

```yaml
  listeners:
  - name: http
    protocol: HTTP
    port: 80
  - name: https
    protocol: HTTPS
    port: 443
    hostname: shop.example.nl
    tls:
      mode: Terminate
      certificateRefs:
      - name: webshop-tls
```

Test met `curl -k --resolve shop.example.nl:443:<adres> https://shop.example.nl/`. De `-k` is nodig omdat het certificaat zelfondertekend is.

# Deel B: Job en CronJob (Lab 1.4)

## Denkvraag: wat doet de seed-Job zonder database?

De pod faalt: `psql` kan de naam `db` niet vinden (`could not translate host name "db" to address`). Met `restartPolicy: Never` maakt de Job per poging een **nieuwe pod**. Met `backoffLimit: 2` komen er dus 3 pods (1 + 2 herkansingen), met een oplopende wachttijd ertussen (10 s, 20 s, ...). Daarna geeft de Job op: conditie `Failed` met reden **`BackoffLimitExceeded`**. De mislukte pods blijven staan, zodat je hun logs kunt lezen.

Zou de Secret `db` ontbreken, dan faalt de pod níet maar blijft hij hangen in `CreateContainerConfigError`. Dat telt niet als poging, dus de Job wacht dan eindeloos. Daarom maak je de Secret in deel A.

## Opdracht B1: seed.yaml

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

## Opdracht B2: rapportage.yaml

Zie [`../webshop/40-cronjob.yaml`](../webshop/40-cronjob.yaml). Waar het vaak misgaat:

| Fout | Gevolg |
|---|---|
| `timeZone` of `concurrencyPolicy` onder `jobTemplate` gezet | `unknown field` bij `--dry-run=server` |
| Labels in `spec.jobTemplate.metadata` in plaats van `spec.jobTemplate.spec.template.metadata` | De Job heeft het label, de pod niet. In lab 06 mag de rapportage dan niet bij de database |
| `$POSTGRES_USER` tussen dubbele quotes op de command line van `kubectl create` | Je eigen shell vult hem in (leeg) in plaats van de container. Gebruik enkele quotes |

## Extra uitdaging (deel B)

- `restartPolicy: Always` is **niet toegestaan** in een Job: `Unsupported value: "Always"`. Een Job moet kunnen eindigen.
- Met `restartPolicy: OnFailure` blijft het bij **één pod**: de container wordt in dezelfde pod herstart. Je ziet het aantal `RESTARTS` oplopen in plaats van nieuwe pods.
- `successfulJobsHistoryLimit: 3` en `failedJobsHistoryLimit: 1` bepalen hoeveel Jobs er bewaard blijven.
- Een Job is na het aanmaken grotendeels **immutable**: `kubectl apply` met een andere template faalt. Verwijder hem en maak hem opnieuw.
