# Lab 01: YAML lezen en een pod starten

| | |
|---|---|
| **Tijd** | 10 minuten |
| **Doel** | Je kunt een YAML-manifest regel voor regel verklaren, laat kubectl YAML voor je genereren en start de Webshop-API als pod |
| **CKA-domein** | Workloads & Scheduling, Troubleshooting |
| **Startsituatie** | Je cluster uit lab 00 met de namespace `webshop`. Achterstand? `./setup.sh 01` |

> **Denkvraag vooraf**
> Elk Kubernetes-object heeft vier velden op het hoogste niveau. Welke vier? En welk van die vier schrijf je zelf nooit, maar vult Kubernetes voor je in?

## Opdracht 1: YAML laten schrijven en verklaren (4 min)

Laat kubectl een pod-manifest voor de Webshop-API maken, zonder hem aan te maken:

```bash
cd ~/k8s-learnings/avond-1/01-yaml-en-pod
kubectl run api --image=ghcr.io/stefanprodan/podinfo:6.16.0 --port=9898 \
  --labels="app=webshop-api,tier=backend" \
  --dry-run=client -o yaml > api-pod.yaml
cat api-pod.yaml
```

Bespreek met je buurman per regel wat hij doet. Gebruik daarbij:

```bash
kubectl explain pod
kubectl explain pod.spec.containers
kubectl explain pod.spec.containers.ports --recursive | head -20
```

Beantwoord:
1. Welke regels kun je weglaten zonder dat er iets verandert? (tip: wat is `{}` of `null`?)
2. Wat is het verschil tussen `metadata.labels` en een `selector`? Waar zie je straks een selector terug?
3. Waarom staat er een `-` voor `name: api` onder `containers`?

## Opdracht 2: Pod starten en onderzoeken (3 min)

```bash
kubectl apply -f api-pod.yaml
kubectl get pod api -o wide
kubectl describe pod api      # lees vooral het blok Events onderaan
kubectl logs api
```

Test of de API antwoordt, vanuit een tijdelijke pod in het cluster:

```bash
POD_IP=$(kubectl get pod api -o jsonpath='{.status.podIP}')
kubectl run tmp --rm -it --restart=Never --image=busybox:1.37 -- wget -qO- http://$POD_IP:9898/api/info
```

> **Denkvraag:** je gebruikt nu het IP-adres van de pod. Wat gebeurt er met dat adres als de pod opnieuw wordt gemaakt? (Antwoord volgt in lab 04.)

## Opdracht 3: Vind de fouten (3 min)

In [`kapot-pod.yaml`](kapot-pod.yaml) zitten drie fouten. Zoek ze eerst met je ogen, daarna met Kubernetes:

```bash
kubectl apply -f kapot-pod.yaml --dry-run=server
```

Herstel het bestand tot `--dry-run=server` geen fouten meer geeft, en start de pod. Ruim hem daarna op: `kubectl delete pod api-test`.

<details>
<summary>Hint 1</summary>

Let op hoofdletters, op het type van een waarde (tekst of getal) en op het aantal spaties.
</details>

<details>
<summary>Hint 2</summary>

`kubectl explain pod.spec.containers.ports.containerPort` vertelt welk type het veld moet zijn. YAML is hoofdlettergevoelig: kijk naar `kind`.
</details>

<details>
<summary>Hint 3</summary>

De fouten zitten in de regels `kind:`, `containerPort:` en `resources:`. Die laatste staat op de verkeerde diepte (3 spaties in plaats van 4).
</details>

## Controle

```bash
cd ~/k8s-learnings/avond-1 && ./check.sh 01
```

## Extra uitdaging

- Start de container die je in lab 00 hebt gebouwd als pod en bekijk de pagina via een tijdelijke pod:
  ```bash
  kubectl run mijn-frontend --image=$ACR.azurecr.io/webshop-frontend:v1 --port=8080
  kubectl run tmp --rm -it --restart=Never --image=busybox:1.37 -- \
    wget -qO- http://$(kubectl get pod mijn-frontend -o jsonpath='{.status.podIP}'):8080
  ```
  Zie je `ImagePullBackOff`? Wat zegt `kubectl describe pod mijn-frontend`? Denk aan `--attach-acr`.
- Haal de *volledige* YAML op van de draaiende pod met `kubectl get pod api -o yaml`. Welke velden heeft Kubernetes zelf toegevoegd? Wat staat er onder `status`?

[Uitwerking](../uitwerkingen/01-yaml-en-pod.md) (na de nabespreking)
