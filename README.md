
## Create the scaffolding directoy
```shell
./vks-package-scaffold.sh trivy-operator 0.0.6 us-central1-docker.pkg.dev/navneet-410819/whoami6443-public/vks-package

```
## Add the helm repo, download the values.yaml, configure and modify and use it genrate a templatized yaml. 

```shell
cd trivy-operator/distribution

helm repo add aqua https://aquasecurity.github.io/helm-charts/
helm show values aqua/trivy-operator > values.yaml

helm template trivy-operator aqua/trivy-operator -n trivy-operator -f trivy-operator-values.yaml --include-crds  > trivy-operator.yaml


# append the contents of sample-namespace.yaml to the generated manifest to create namaspace with requried PSA 

cp trivy-operator.yaml ./config/_ytt_lib/bundle/config/upstream

cd to the root of the pacakge folder and execute 
kctrl package init

kctrl package release --openapi-schema --version 0.0.6 --build-ytt-validations

ls -1 carvel-artifacts/packages/trivy-operator.fling.vsphere.vmware.com
metadata.yml
package.yml

```

## Create a Package repository with the updated package/package metadata.
```shell
./vks-package-repo.sh vks-custom-packages trivy-operator

imgpkg push -b us-central1-docker.pkg.dev/navneet-410819/whoami6443-public/vks-package/vks-custom-packages:0.0.1 -f ./vks-custom-packages
```

## Validation of Package repository services package properly -

```shell
vcf package repository add vks-custom-packages --url us-central1-docker.pkg.dev/navneet-410819/whoami6443-public/vks-package/vks-custom-packages:0.0.1 -n tkg-system
vcf package available list -n tkg-system --wide
vcf package install trivy-pkg -n tkg-system --package trivy-operator.fling.vsphere.vmware.com --version 0.0.6
vcf package installed list -n tkg-system 
  NAME                    PACKAGE-NAME                              PACKAGE-VERSION        STATUS
  ...
  trivy-pkg               trivy-operator.fling.vsphere.vmware.com   0.0.6                  Reconcile succeeded

kubectl get pods -n trivy-operator  

NAME                              READY   STATUS    RESTARTS   AGE
trivy-operator-6475b58bc4-vqzhz   1/1     Running   0          6m6s
trivy-server-0                    1/1     Running   0          6m6s
```

## Cleanup 
```shell
vcf package installed delete -n tkg-system trivy-pkg                                                                                                                 
Delete package install 'trivy-pkg' from namespace 'tkg-system'

Continue? [yN]: y


3:05:49AM: Deleting package install 'trivy-pkg' from namespace 'tkg-system'
3:05:49AM: Waiting for deletion of package install 'trivy-pkg' from namespace 'tkg-system'
3:05:49AM: Waiting for generation 2 to be observed
...

vcf package repository delete vks-custom-packages -n tkg-system

Deleting package repository 'vks-custom-packages' in namespace 'tkg-system'

Continue? [yN]: y

3:08:08AM: Waiting for package repository reconciliation for 'vks-custom-packages'
3:08:16AM: Package repository 'vks-custom-packages' in namespace 'tkg-system' deleted
3:08:16AM: packagerepository/vks-custom-packages (packaging.carvel.dev/v1alpha1) namespace: tkg-system: DeletionSucceeded
```

## Configure Addon repo and addon on the Supervisor 
```yaml
apiVersion: addons.kubernetes.vmware.com/v1alpha1
kind: AddonRepository
metadata:
  name: custom-addonrepository-0.0.1
  namespace: vmware-system-vks-public
  annotations:
    addons.kubernetes.vmware.com/package-offerings: |
      {
        "repositoryVersion": "0.0.1",
        "packages": {
          "trivy-operator.fling.vsphere.vmware.com": {
            "versions": ["0.0.5"]
          }
        }
      }
spec:
  fetch:
    imgpkgBundle:
      imageURL: us-central1-docker.pkg.dev/navneet-410819/whoami6443-public/vks-package/vks-custom-packages:0.0.1
  targetRepositoryName: custom-packages
  version: 0.0.1
---
apiVersion: addons.kubernetes.vmware.com/v1alpha1
kind: AddonRepositoryInstall
metadata:
  name: custom-addon-repo-install
  namespace: vmware-system-vks-public
spec:
  addonRepositoryRef:
    name: custom-addonrepository-0.0.1
    namespace: vmware-system-vks-public
```


```bash
kubectl get pkg  -n vmware-system-vks-public
...
trivy-operator.fling.vsphere.vmware.com.0.0.6                             trivy-operator.fling.vsphere.vmware.com             0.0.6                                  1m29s
...

kubectl get pkgm -n vmware-system-vks-public trivy-operator.fling.vsphere.vmware.com -o json |jq -r '.metadata.uid'
kubectl get pkg  -n vmware-system-vks-public trivy-operator.fling.vsphere.vmware.com.0.0.5 -o json|jq  -r '.metadata.uid'
```

```yaml
apiVersion: addons.kubernetes.vmware.com/v1alpha1
kind: Addon
metadata:
  name: trivy-operator
  namespace: vmware-system-vks-public
  labels:
    addon.kubernetes.vmware.com/addon-name: trivy-operator
  ownerReferences:
  - apiVersion: data.packaging.carvel.dev/v1alpha1
    kind: PackageMetadata
    name: trivy-operator.fling.vsphere.vmware.com
    uid: 1fcc9aab-54e6-4186-a32e-f741e4fda8d6 # kubectl get pkgm -n vmware-system-vks-public trivy-operator.fling.vsphere.vmware.com -o json |jq -r '.metadata.uid'
spec:
  description: Trivy operator
---
apiVersion: addons.kubernetes.vmware.com/v1alpha1
kind: AddonRelease
metadata:
  name: trivy-operator.fling.vsphere.vmware.com.0.0.6
  namespace: vmware-system-vks-public
  labels:
    addon.kubernetes.vmware.com/addon-name: trivy-operator
  ownerReferences:
  - apiVersion: data.packaging.carvel.dev/v1alpha1
    kind: Package
    name: trivy-operator.fling.vsphere.vmware.com.0.0.6
    uid: ab27cd57-1462-4c17-96cd-bb17d9607575 # kubectl get pkg  -n vmware-system-vks-public trivy-operator.fling.vsphere.vmware.com.0.0.5 -o json|jq  -r '.metadata.uid'
spec:
  addonRef:
    name: trivy-operator
  package:
    refName: trivy-operator.fling.vsphere.vmware.com
    version: 0.0.6
  version: 0.0.6
```


### Add AddonInstall for cluster 
```yaml
apiVersion: addons.kubernetes.vmware.com/v1alpha1
kind: AddonInstall
metadata:
  name: cluster-trivy
  namespace: demo1
spec:
  addonRef:
    name: trivy-operator
  clusters:
  - selector:
      matchLabels:
        cluster.x-k8s.io/cluster-name: workload-vsphere-vks2
```


## Deploy a VKS cluster in the demo1 vsphere Namespace called workload-vsphere-vks2  and trivy-operator is installed on it.