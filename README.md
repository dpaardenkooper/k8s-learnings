# Kubernetes in de praktijk (CKA-vervolgtraining)

Labs voor de vierdaagse vervolgtraining van IT-Impressive, gebaseerd op het CKA-curriculum.
De training volgt op "Introduction K8S". Elke avond is ongeveer 25% uitleg en 75% zelf doen.
Alles gebeurt in de les: er zijn geen thuisopdrachten.

| Avond | Onderwerp | Labs |
|---|---|---|
| 1 | Applicatie opbouw | [avond-1](avond-1/) |
| 2 | Beheer (patching, Kured, upgrades, backup) | volgt |
| 3 | Automation en clusteropbouw (Helm, Kustomize, GitOps) | volgt |
| 4 | Security | volgt |

## Rode draad: de Webshop

Alle avonden werken we met dezelfde demo-applicatie, de **Webshop**:

```
             internet
                |
        [ Gateway (Envoy) ]          namespace envoy-gateway-system
                |
   +------------+---------------------------------------------+
   |            v                     namespace webshop       |
   |      frontend (nginx) --/api--> api (podinfo)             |
   |                                                           |
   |      seed-Job / rapportage-CronJob -----> db (PostgreSQL) |
   |                                             |             |
   |                                        PVC (Azure Disk)   |
   +-----------------------------------------------------------+
```

- **frontend**: nginx met een statische pagina, stuurt `/api/` door naar de API
- **api**: [podinfo](https://github.com/stefanprodan/podinfo) als stand-in voor een echte API
- **db**: PostgreSQL met een PersistentVolumeClaim
- **seed** (Job) vult de database, **rapportage** (CronJob) telt elke nacht de bestellingen

## Voorwaarden voor deelname

- Een eigen Azure-subscription met betaalmethode (een free trial heeft vaak te weinig quota)
- Rechten om resource groups, AKS en een container registry aan te maken (Owner of Contributor + User Access Administrator)
- Quota voor minimaal 6 vCPU van de serie `Standard_DSv5` in de gekozen regio
- Een browser: alle opdrachten draaien in [Azure Cloud Shell](https://shell.azure.com), je hoeft niets te installeren

## Naslag

Tijdens de labs gebruik je, net als op het CKA-examen, alleen [kubernetes.io/docs](https://kubernetes.io/docs/) als naslag.
