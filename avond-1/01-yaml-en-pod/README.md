# Lab 01: Zelf een Pod bouwen

| | |
|---|---|
| **Tijd** | 10 minuten |
| **Doel** | Je schrijft zelf je eerste YAML-manifest, start de Webshop-frontend als pod en onderzoekt hem met `get`, `describe` en `logs` |
| **CKA-domein** | Workloads & Scheduling, Troubleshooting |
| **Startsituatie** | Je cluster uit lab 00 met de namespace `webshop`. Achterstand? `./setup.sh 01` |

> **Denkvraag vooraf**
> Elk Kubernetes-object heeft vier velden op het hoogste niveau. Welke vier? En welk van die vier schrijf je zelf nooit, maar vult Kubernetes voor je in?

## Spiekbriefje: de vorm van een Pod

```yaml
apiVersion: v1           # welke API-versie
kind: Pod                # wat voor object (let op: hoofdletter)
metadata:                # wie is het
  name: ...
  namespace: ...
  labels:                # etiketten: sleutel: waarde
    ...: ...
spec:                    # wat wil je
  containers:            # een lijst, elk item begint met "- "
  - name: ...
    image: ...
    ports:
    - containerPort: ...   # een getal, geen tekst
```

YAML-regels: **inspringen met spaties** (nooit tabs), twee spaties per niveau, en alles wat op hetzelfde niveau staat, begint in dezelfde kolom.

## Opdracht 1: Schrijf pod.yaml (4 min)

Maak in de map van dit lab een bestand `pod.yaml` voor een Pod met:
- naam `frontend`, namespace `webshop`
- label `app: webshop-frontend`
- één container met de naam `nginx` en image `nginxinc/nginx-unprivileged:1.27-alpine`
- containerPort `8080`

```bash
cd ~/k8s-learnings/avond-1/01-yaml-en-pod
code pod.yaml          # of: nano pod.yaml
```

Laat de API-server je bestand controleren voordat je hem echt toepast:

```bash
kubectl apply -f pod.yaml --dry-run=server
```

## Opdracht 2: Starten en onderzoeken (4 min)

```bash
kubectl apply -f pod.yaml
kubectl get pods
kubectl get pod frontend -o wide        # op welke node? welk IP?
kubectl describe pod frontend           # lees vooral het blok Events onderaan
kubectl logs frontend
```

Test of nginx antwoordt, vanuit een tijdelijke pod in het cluster:

```bash
POD_IP=$(kubectl get pod frontend -o jsonpath='{.status.podIP}')
kubectl run tmp --rm -it --restart=Never --image=busybox:1.36 -- wget -qO- http://$POD_IP:8080
```

Kijk daarna nog eens naar `kubectl logs frontend`. Wat is er bijgekomen?

> **Denkvraag:** je gebruikt nu het IP-adres van de pod. Wat gebeurt er met dat adres als de pod opnieuw wordt gemaakt? (Antwoord volgt in lab 04.)

## Opdracht 3: Opruimen (1 min)

```bash
kubectl delete pod frontend
kubectl get pods
```

> **Denkvraag:** de pod is weg en komt niet terug. Waarom niet? Wat heb je nodig om een pod automatisch terug te laten komen? (Antwoord: lab 02.)

<details>
<summary>Hint 1</summary>

Laat kubectl het voorwerk doen en vergelijk met je eigen bestand:
`kubectl run frontend --image=nginxinc/nginx-unprivileged:1.27-alpine --port=8080 --labels=app=webshop-frontend --dry-run=client -o yaml`
</details>

<details>
<summary>Hint 2</summary>

Foutmelding `error converting YAML to JSON`? Dan klopt de inspringing niet. `name`, `image` en `ports` onder de container moeten in precies dezelfde kolom beginnen.
</details>

<details>
<summary>Hint 3</summary>

De uitwerking staat in [uitwerkingen/01-yaml-en-pod.md](../uitwerkingen/01-yaml-en-pod.md).
</details>

## Controle

```bash
cd ~/k8s-learnings/avond-1 && ./check.sh 01
```

## Extra uitdaging

- In [`kapot-pod.yaml`](kapot-pod.yaml) zitten drie fouten. Zoek ze eerst met je ogen, dan met `kubectl apply -f kapot-pod.yaml --dry-run=server`, en herstel ze.
- Haal de *volledige* YAML op van een draaiende pod met `kubectl get pod <naam> -o yaml`. Welke velden heeft Kubernetes zelf toegevoegd? Wat staat er onder `status`?
- Start de container die je in lab 00 hebt gebouwd: `kubectl run mijn-frontend --image=$ACR.azurecr.io/webshop-frontend:v1 --port=8080` en bekijk de pagina via een tijdelijke pod. Zie je `ImagePullBackOff`? Wat zegt `kubectl describe pod mijn-frontend`?

[Uitwerking](../uitwerkingen/01-yaml-en-pod.md) (na de nabespreking)
