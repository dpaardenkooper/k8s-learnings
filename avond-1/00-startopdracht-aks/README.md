# Lab 00: Bouw je eigen AKS-cluster (startopdracht)

| | |
|---|---|
| **Tijd** | 25 minuten |
| **Doel** | Je hebt een eigen, werkend AKS-cluster met drie nodes, en je hebt je eerste eigen container-image gebouwd |
| **CKA-domein** | Cluster Architecture, Installation & Configuration |
| **Startsituatie** | Een lege Azure-subscription en een browser |

> **Denkvraag vooraf**
> Je maakt zo een cluster met drie nodes. Welke onderdelen van Kubernetes draaien er straks op *jouw* nodes, en welke beheert Microsoft voor je? Schrijf het op en vergelijk na stap 4 met `kubectl get pods -n kube-system -o wide`.

## Stap 1: Cloud Shell openen (3 min)

1. Ga naar [shell.azure.com](https://shell.azure.com) en log in met je eigen account.
2. Kies **Bash**.
3. Kies bij de eerste keer **Mount storage account** en laat Azure er een aanmaken. Dan blijven je bestanden bewaard tussen sessies.

Controleer dat je in de juiste subscription zit:

```bash
az account show --query "{subscription:name, id:id}" -o table
# zit je in de verkeerde? az account list -o table && az account set --subscription "<naam>"
```

Clone de labs:

```bash
git clone https://github.com/dpaardenkooper/k8s-learnings.git
cd ~/k8s-learnings/avond-1
chmod +x setup.sh check.sh
```

## Stap 2: Cluster aanmaken (5 min typen, daarna 5 tot 10 min wachten)

Zet eerst een paar variabelen. Kies een eigen, unieke naam voor de registry (alleen kleine letters en cijfers, bijvoorbeeld je initialen plus een getal):

```bash
export RG=rg-k8s-training
export LOCATION=westeurope
export CLUSTER=aks-webshop
export ACR=acrwebshop$RANDOM        # moet wereldwijd uniek zijn
echo "export RG=$RG LOCATION=$LOCATION CLUSTER=$CLUSTER ACR=$ACR" >> ~/.bashrc
```

Maak de resource group en een container registry:

```bash
az group create --name $RG --location $LOCATION -o table
az acr create --resource-group $RG --name $ACR --sku Basic -o table
```

Maak het cluster. Met `--no-wait` krijg je je prompt direct terug, zodat je verder kunt terwijl Azure bouwt:

```bash
az aks create \
  --resource-group $RG \
  --name $CLUSTER \
  --tier free \
  --node-count 3 \
  --node-vm-size Standard_D2s_v5 \
  --network-plugin azure \
  --network-plugin-mode overlay \
  --network-dataplane cilium \
  --attach-acr $ACR \
  --generate-ssh-keys \
  --no-wait
```

Wat betekenen die opties?

| Optie | Waarom |
|---|---|
| `--tier free` | Je betaalt niet voor de control plane, alleen voor de drie VM's |
| `--node-vm-size Standard_D2s_v5` | 2 vCPU en 8 GB per node, genoeg voor de Webshop plus een Gateway |
| `--network-plugin azure --network-plugin-mode overlay` | Azure CNI Overlay: pods krijgen een IP uit een eigen adresreeks, niet uit je VNet |
| `--network-dataplane cilium` | Cilium als dataplane. Dat zorgt ook dat **NetworkPolicies** worden afgedwongen (lab 06) |
| `--attach-acr` | Het cluster mag images uit jouw registry pullen zonder wachtwoord |

> **Foutmelding over quota of rechten?** Kijk bij [Problemen oplossen](#problemen-oplossen) onderaan.

## Stap 3: Terwijl het cluster bouwt: een container in 5 minuten (10 min)

Een container is een proces met een eigen bestandssysteem (het image) dat geïsoleerd draait op een host. Je bouwt nu zelf een image voor de Webshop-frontend.

Cloud Shell heeft geen Docker. Daarom laat je Azure Container Registry het image bouwen met `az acr build`. Bekijk eerst de twee bestanden:

```bash
cd ~/k8s-learnings/avond-1/00-startopdracht-aks/container
cat Dockerfile
cat index.html
```

> **Denkvraag:** in de Dockerfile staat `FROM nginxinc/nginx-unprivileged`. Waarom zou je een *unprivileged* image willen? En wat zou er gebeuren als je in de Dockerfile `EXPOSE 8080` weglaat?

Pas in `index.html` de tekst `JOUW NAAM` aan naar je eigen naam (gebruik `code index.html` of `nano index.html`) en bouw het image:

```bash
az acr build --registry $ACR --image webshop-frontend:v1 .
```

Bekijk het resultaat:

```bash
az acr repository show-tags --name $ACR --repository webshop-frontend -o table
```

In lab 01 start je dit image als pod in je cluster.

## Stap 4: Verbinden met je cluster (5 min)

Wacht tot het cluster klaar is:

```bash
az aks wait --resource-group $RG --name $CLUSTER --created --interval 30
az aks get-credentials --resource-group $RG --name $CLUSTER --overwrite-existing
```

Maak kennis met je cluster:

```bash
kubectl get nodes -o wide
kubectl get pods -n kube-system -o wide
kubectl get storageclass
kubectl top nodes
```

> **Denkvraag (terugblik):** je ziet geen pods voor `kube-apiserver`, `etcd` of `kube-scheduler`. Waar zijn die? Wat betekent dat voor avond 2, als we een cluster gaan upgraden en etcd gaan back-uppen?

Maak de namespace voor de Webshop en zet hem als standaard:

```bash
kubectl create namespace webshop
kubectl config set-context --current --namespace=webshop
```

## Controle

```bash
cd ~/k8s-learnings/avond-1
./check.sh 00
```

## Extra uitdaging

- Bekijk welke Azure-resources er zijn gemaakt in de *node resource group*:
  ```bash
  az aks show -g $RG -n $CLUSTER --query nodeResourceGroup -o tsv
  az resource list -g $(az aks show -g $RG -n $CLUSTER --query nodeResourceGroup -o tsv) -o table
  ```
  Welke resource hoort bij de nodes, en welke bij het netwerk? In lab 07 komen hier disks bij.
- Welke Kubernetes-versie draait je cluster, en welke versies kun je naar upgraden?
  `az aks get-upgrades -g $RG -n $CLUSTER -o table`

<details>
<summary>Hint 1</summary>

`az aks create` geeft met `--no-wait` direct je prompt terug. Met `az aks show -g $RG -n $CLUSTER --query provisioningState -o tsv` zie je hoe ver het is.
</details>

<details>
<summary>Hint 2</summary>

`kubectl` werkt niet? Dan mist je kubeconfig. Draai `az aks get-credentials` opnieuw en kijk met `kubectl config current-context` of je naar het goede cluster wijst.
</details>

<details>
<summary>Hint 3</summary>

`az acr build` faalt met "registry not found"? Controleer `echo $ACR`. Na een nieuwe Cloud Shell-sessie zijn variabelen weg als je de `echo ... >> ~/.bashrc` hebt overgeslagen.
</details>

## Problemen oplossen

| Melding | Oplossing |
|---|---|
| `QuotaExceeded` of `Operation could not be completed as it results in exceeding approved ... Cores quota` | Kies een andere regio (`export LOCATION=northeurope`) of vraag quota aan via Portal > Quotas. Een free trial heeft vaak maar 4 vCPU |
| `AuthorizationFailed` bij `--attach-acr` | Je mag geen rollen toewijzen. Maak het cluster zonder `--attach-acr` en vraag je beheerder om `az aks update -g $RG -n $CLUSTER --attach-acr $ACR`. Lab 01 werkt ook zonder eigen image |
| `The VM size of Standard_D2s_v5 is not allowed` | Kies `Standard_D2as_v5` of kijk welke maten er zijn: `az vm list-skus -l $LOCATION --size Standard_D2 -o table` |
| Cloud Shell valt weg na 20 minuten niets doen | Open Cloud Shell opnieuw en draai `source ~/.bashrc`. Je cluster draait gewoon door |

## Opruimen na afloop

Aan het eind van de avond (of als je klaar bent met oefenen) verwijder je alles in één keer:

```bash
az group delete --name $RG --yes --no-wait
kubectl config delete-context $CLUSTER
```

Wil je het cluster bewaren voor avond 3 of 4? Stop het dan, zodat je alleen nog voor de disks betaalt:

```bash
az aks stop  --resource-group $RG --name $CLUSTER
az aks start --resource-group $RG --name $CLUSTER   # volgende keer weer aanzetten
```
