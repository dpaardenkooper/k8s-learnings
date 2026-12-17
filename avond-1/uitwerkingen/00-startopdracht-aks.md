# Uitwerking lab 00: Bouw je eigen AKS-cluster

## Denkvraag: wat draait er op jouw nodes?

Op AKS beheert Microsoft de **control plane**: `kube-apiserver`, `etcd`, `kube-scheduler` en `kube-controller-manager` draaien in een door Microsoft beheerde omgeving en zie je niet als pods.

Op jouw nodes draaien:
- `kubelet` en de container runtime (`containerd`) als processen op de VM, niet als pod
- in `kube-system`: `coredns`, `metrics-server`, `cilium` (dataplane en NetworkPolicies, vervangt kube-proxy), `cloud-node-manager`, de CSI-drivers voor Azure Disk en Azure Files (`csi-azuredisk-node`, `csi-azurefile-node`), `konnectivity-agent` (tunnel naar de control plane) en nog een paar AKS-add-ons

**Gevolg voor avond 2:** een upgrade met `kubeadm` en een etcd-backup met `etcdctl` kun je op AKS niet zelf doen. Daarom bouwen we op avond 2 een eigen kubeadm-cluster.

## Denkvraag: unprivileged image en EXPOSE

- `nginxinc/nginx-unprivileged` draait als gebruiker `nginx` (UID 101) in plaats van root en luistert daarom op 8080 (poorten onder 1024 vragen root-rechten). Breekt iemand uit de applicatie, dan is hij geen root in de container. In avond 4 dwingen we dit af met Pod Security (`runAsNonRoot`).
- `EXPOSE` is alleen documentatie. Zonder `EXPOSE` werkt de container precies hetzelfde. Ook `containerPort` in een pod is grotendeels documentatie: verkeer naar een poort die niet in de spec staat, komt gewoon aan.

## Veelvoorkomende problemen

| Probleem | Oorzaak en oplossing |
|---|---|
| `az aks create` faalt op quota | Free trial of nieuwe subscription heeft vaak 4 of 10 vCPU per regio. Andere regio of quota-aanvraag. Daarom staat quota in de checklist vooraf |
| `--attach-acr` faalt met `AuthorizationFailed` | Cursist is Contributor maar geen Owner, en mag dus geen rollen toewijzen. Cluster zonder `--attach-acr` maken en lab 01 extra overslaan |
| Variabelen weg na herstart Cloud Shell | `source ~/.bashrc`, of opnieuw `export` |
| `kubectl top nodes` geeft `metrics not available yet` | metrics-server heeft na het aanmaken van het cluster 1 tot 2 minuten nodig |

## Trainer-tip

Laat cursisten bij binnenkomst direct stap 1 en 2 doen, nog voor je uitleg. Het cluster bouwt dan terwijl jij de avond introduceert. Gebruik de wachttijd voor de uitleg over containers (stap 3).
