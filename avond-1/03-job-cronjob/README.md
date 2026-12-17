# Lab 03: Secrets, Job en CronJob

Dit lab bestaat uit twee delen. In het deck zijn dat **Lab 1.3 Secrets voor de Webshop** en **Lab 1.4 Job en CronJob**.

| | |
|---|---|
| **Tijd** | Deel A 10 minuten, deel B 10 minuten |
| **Doel** | Je maakt Secrets voor een wachtwoord, een token en een TLS-certificaat en gebruikt een Secret in een Deployment. Daarna maak je de seed-Job, zie je hoe een Job omgaat met fouten, en maak je de nachtelijke rapportage als CronJob |
| **CKA-domein** | Workloads & Scheduling (ConfigMaps en Secrets), Troubleshooting |
| **Startsituatie** | Deployments `api` en `frontend` in namespace `webshop`. Achterstand? `./setup.sh 03` |

---

# Deel A: Secrets voor de Webshop (Lab 1.3)

## Achtergrond in het kort

Een Secret is een object met sleutel/waarde-paren voor gevoelige gegevens: wachtwoorden, tokens, certificaten. Pods gebruiken een Secret als **omgevingsvariabelen** of als **bestanden** in een volume. Zo staat het wachtwoord niet in je image en niet in je Deployment-YAML.

| Type | Maak je met | Voor |
|---|---|---|
| `Opaque` | `kubectl create secret generic` | Wachtwoorden, tokens, alles wat je zelf verzint |
| `kubernetes.io/tls` | `kubectl create secret tls` | Een certificaat (`tls.crt`) plus private key (`tls.key`), bijvoorbeeld voor HTTPS op een Gateway |
| `kubernetes.io/dockerconfigjson` | `kubectl create secret docker-registry` | Inloggen bij een private container registry |

> **Denkvraag vooraf**
> Iemand voert `kubectl get secret db -o yaml` uit. Is het wachtwoord dan nog geheim? Schrijf op wat je denkt dat er in de uitvoer staat.

## Opdracht A1: Wachtwoord voor de database (2 min)

Maak in namespace `webshop` een Secret `db` met drie sleutels. De Job, de CronJob en straks de database (lab 07) lezen hieruit hun inloggegevens.

```bash
kubectl create secret generic db \
  --from-literal=POSTGRES_USER=webshop \
  --from-literal=POSTGRES_PASSWORD=training-only-123 \
  --from-literal=POSTGRES_DB=webshop
kubectl get secret db
kubectl describe secret db          # toont de sleutels en de grootte, niet de waarden
```

Lukt dit niet? De reserve staat in [`db-secret.yaml`](db-secret.yaml): `kubectl apply -f db-secret.yaml`.

## Opdracht A2: Een API-token (3 min)

Maak een Secret `api-token` met één sleutel `token`:

```bash
kubectl create secret generic api-token --from-literal=token=s3cr3t-abc123
```

Bekijk hem nu zoals een collega met leesrechten dat zou doen:

```bash
kubectl get secret api-token -o yaml
kubectl get secret api-token -o jsonpath='{.data.token}'; echo
kubectl get secret api-token -o jsonpath='{.data.token}' | base64 -d; echo
```

Vergelijk met je antwoord op de denkvraag.

## Opdracht A3: Een TLS-certificaat (3 min)

Maak een zelfondertekend certificaat voor `shop.example.nl` en zet het in een Secret van het type TLS:

```bash
cd ~/k8s-learnings/avond-1/03-job-cronjob
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout tls.key -out tls.crt -subj "/CN=shop.example.nl"
kubectl create secret tls webshop-tls --cert=tls.crt --key=tls.key
kubectl get secret webshop-tls
kubectl describe secret webshop-tls
```

Welk type heeft deze Secret, en welke twee sleutels zitten erin? Lees het certificaat terug uit het cluster:

```bash
kubectl get secret webshop-tls -o jsonpath='{.data.tls\.crt}' | base64 -d | openssl x509 -noout -subject -enddate
```

Ruim de bestanden daarna op: `rm tls.key tls.crt`. De private key hoort niet in je homedirectory (en zeker niet in Git).

## Opdracht A4: Het token gebruiken in de API (2 min)

Geef de API het token als omgevingsvariabele, met de prefix `API_`:

```bash
kubectl set env deployment/api --from=secret/api-token --prefix=API_
kubectl rollout status deployment/api
kubectl exec deploy/api -- printenv API_TOKEN
```

kubectl meldt `key token transferred to TOKEN`: omgevingsvariabelen schrijf je in hoofdletters, dus kubectl maakt van de sleutel `token` met de prefix `API_` de variabele `API_TOKEN`.

> **Denkvraag:** waarom start de Deployment opnieuw uit na `set env`? En wat gebeurt er met de omgevingsvariabele als je de Secret later aanpast?

Bekijk hoe kubectl dit in de Deployment heeft gezet:

```bash
kubectl get deploy api -o jsonpath='{.spec.template.spec.containers[0].env}' ; echo
```

<details>
<summary>Hint 1</summary>

`kubectl create secret --help` toont de drie soorten. Bij `generic` herhaal je `--from-literal=SLEUTEL=waarde` voor elke sleutel.
</details>

<details>
<summary>Hint 2</summary>

`error: failed to create secret secrets "db" already exists`? Dan heb je hem al. Verwijderen en opnieuw maken: `kubectl delete secret db`. Wil je hem bijwerken zonder te verwijderen:
`kubectl create secret generic db --from-literal=... --dry-run=client -o yaml | kubectl apply -f -`
</details>

<details>
<summary>Hint 3</summary>

`printenv API_TOKEN` geeft niets? `kubectl set env` maakt van de sleutel `token` met prefix `API_` de variabele `API_TOKEN`. Controleer met `kubectl exec deploy/api -- printenv | grep API_`. Zie je hem nog niet, wacht dan tot de rollout klaar is: de oude pods hebben de variabele niet.
</details>

## Extra uitdaging (deel A)

- Zet het TLS-certificaat op de Gateway uit lab 05: voeg een listener `https` op poort 443 toe met `tls.certificateRefs` naar `webshop-tls`, en test met `curl -k -H "Host: shop.example.nl" https://<adres>/`.
- Mount de Secret `api-token` als **bestand** in `/etc/api` in plaats van als variabele. Pas de Secret daarna aan. Wat zie je na een minuut in het bestand, en wat in de variabele?
- Bedenk twee manieren waarop een Secret alsnog uitlekt, ook al staat hij niet in Git. (Avond 4: RBAC en encryptie van etcd.)

---

# Deel B: Job en CronJob (Lab 1.4)

> **Denkvraag vooraf**
> Een Deployment zorgt dat een pod *altijd* draait. Een Job zorgt dat een pod *één keer goed* afloopt. De database bestaat nog niet (die komt in lab 07). Wat gaat de seed-Job straks doen? Hoe vaak probeert hij het, en hoe ziet het eruit als hij opgeeft?

De Job en de CronJob halen hun inloggegevens uit de Secret `db` uit opdracht A1. Controleer dat die er is: `kubectl get secret db`.

## Opdracht B1: Seed-Job (5 min)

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

## Opdracht B2: Rapportage als CronJob (4 min)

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

## Extra uitdaging (deel B)

- Probeer `restartPolicy: Always` in je Job. Wat zegt `kubectl apply --dry-run=server`? Waarom?
- Zet `restartPolicy: OnFailure` in plaats van `Never` en start de Job opnieuw (eerst `kubectl delete job seed`). Wat is het verschil in het aantal pods?
- Zet de schedule tijdelijk op `*/1 * * * *` en kijk met `kubectl get jobs -w` hoe er elke minuut een Job bij komt. Hoeveel blijven er bewaard, en welk veld bepaalt dat? Zet de CronJob daarna stil met `kubectl patch cronjob rapportage -p '{"spec":{"suspend":true}}'` en weer aan met `"suspend":false`.

[Uitwerking](../uitwerkingen/03-job-cronjob.md) (na de nabespreking)
