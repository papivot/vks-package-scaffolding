# Creating and Deploying Carvel Packages on VMware Kubernetes Service (VKS): A Complete Guide

## Introduction

VMware Kubernetes Service (VKS) leverages Carvel, a powerful set of Kubernetes tools, to provide a declarative way to package, distribute, and install applications. In this comprehensive guide, we'll walk through the entire process of:

1. Creating a Carvel package from an existing Helm chart
2. Building a Carvel package repository
3. Validating the package on a VKS cluster
4. Configuring Addon resources on the Supervisor cluster
5. Installing the package on VKS workload clusters

This tutorial uses Trivy Operator as our example application, but the process applies to any Kubernetes application you want to package and distribute.

## Prerequisites

Before we begin, ensure you have the following tools installed:

- **kctrl** - Carvel package controller CLI
- **ytt** - YAML templating tool
- **kbld** - Image building tool
- **imgpkg** - Image packaging tool
- **kapp** - Application deployment tool
- **helm** - Helm CLI (for working with Helm charts)
- **kubectl** - Kubernetes CLI
- **vcf** - VMware Cloud Foundation CLI (for VKS operations)

Access to:
- A VKS Supervisor cluster
- A VKS workload cluster (for validation)
- An OCI registry (Docker registry, GCR, etc.) with push permissions

## Part 1: Creating a Carvel Package from a Helm Chart

### Step 1: Scaffold the Package Structure

We'll use a scaffolding script to create the initial package structure. The script creates all necessary directories and sample files for a VKS package.

```bash
./vks-package-scaffold.sh trivy-operator 0.0.6 us-central1-docker.pkg.dev/navneet-410819/whoami6443-public/vks-package
```

This command creates:
- Package directory structure
- Configuration files for ytt templating
- Sample overlay files
- Package build and resource definitions

**What the script does:**
- Creates directories: `distribution/`, `config/_ytt_lib/bundle/config/upstream/`, and `config/_ytt_lib/bundle/config/overlays/`
- Generates `package-build.yml` for building the package
- Generates `package-resources.yml` for package metadata
- Creates sample namespace overlay with Pod Security Admission (PSA) labels

### Step 2: Extract Helm Chart Manifests

Navigate to the distribution directory and extract the Helm chart:

```bash
cd trivy-operator/distribution

# Add the Helm repository
helm repo add aqua https://aquasecurity.github.io/helm-charts/
helm repo update

# Download the default values
helm show values aqua/trivy-operator > values.yaml

# Customize values as needed (optional)
# Edit values.yaml or create trivy-operator-values.yaml

# Generate Kubernetes manifests from Helm chart
helm template trivy-operator aqua/trivy-operator \
  -n trivy-operator \
  -f trivy-operator-values.yaml \
  --include-crds > trivy-operator.yaml
```

**Key points:**
- `--include-crds` ensures CustomResourceDefinitions are included
- The `-f` flag allows you to override default values
- The output is a templated YAML file ready for Kubernetes

### Step 3: Add Namespace with Pod Security Admission

VKS clusters require Pod Security Admission (PSA) labels on namespaces. The scaffolding script creates a sample namespace file. Append it to your generated manifest:

```bash
# The sample-namespace.yaml contains:
# apiVersion: v1
# kind: Namespace
# metadata:
#   name: trivy-operator
#   labels:
#     pod-security.kubernetes.io/enforce: privileged
#     pod-security.kubernetes.io/enforce-version: latest
#     pod-security.kubernetes.io/audit: privileged
#     pod-security.kubernetes.io/audit-version: latest
#     pod-security.kubernetes.io/warn: privileged
#     pod-security.kubernetes.io/warn-version: latest

cat sample-namespace.yaml >> trivy-operator.yaml
```

### Step 4: Move Manifests to Upstream Directory

Copy the generated manifests to the upstream directory where ytt will process them:

```bash
cp trivy-operator.yaml ../config/_ytt_lib/bundle/config/upstream/
cd ..
```

### Step 5: Initialize and Release the Package

Now we'll use `kctrl` to initialize and release the package:

```bash
# Initialize the package (creates/updates package-build.yml)
kctrl package init

# Release the package with OpenAPI schema and validations
kctrl package release \
  --openapi-schema \
  --version 0.0.6 \
  --build-ytt-validations
```

**What happens during release:**
1. `kctrl` processes the YAML files through ytt templating
2. Builds any container images (if needed)
3. Creates an imgpkg bundle with all package contents
4. Generates Package and PackageMetadata resources
5. Outputs artifacts to `carvel-artifacts/packages/`

**Verify the release:**
```bash
ls -1 carvel-artifacts/packages/trivy-operator.fling.vsphere.vmware.com/
# Should show:
# metadata.yml
# package.yml
```

## Part 2: Creating a Carvel Package Repository

A package repository is a collection of packages that can be distributed and installed on clusters. Let's create one from our package.

### Step 1: Build the Repository Structure

Use the repository script to create the repository structure:

```bash
./vks-package-repo.sh vks-custom-packages trivy-operator
```

**What the script does:**
1. Creates repository directory structure
2. Copies `metadata.yml` to the repository
3. Extracts version from `package.yml` and copies it as `{version}.yml`
4. Uses `kbld` to lock image references
5. Generates `.imgpkg/images.yml` for image locking

### Step 2: Push Repository to Registry

Push the repository bundle to your OCI registry:

```bash
imgpkg push \
  -b us-central1-docker.pkg.dev/navneet-410819/whoami6443-public/vks-package/vks-custom-packages:0.0.1 \
  -f ./vks-custom-packages
```

**Repository structure:**
```
vks-custom-packages/
├── .imgpkg/
│   └── images.yml          # Image lock file
└── packages/
    └── trivy-operator.fling.vsphere.vmware.com/
        ├── metadata.yml     # Package metadata
        └── 0.0.6.yml        # Versioned package definition
```

## Part 3: Validating the Package on VKS Cluster

Before configuring the Supervisor, let's validate that our package works correctly on a VKS cluster.

### Step 1: Add Package Repository to Cluster

```bash
vcf package repository add vks-custom-packages \
  --url us-central1-docker.pkg.dev/navneet-410819/whoami6443-public/vks-package/vks-custom-packages:0.0.1 \
  -n tkg-system
```

### Step 2: Verify Packages Are Available

List available packages:

```bash
vcf package available list -n tkg-system --wide
```

You should see `trivy-operator.fling.vsphere.vmware.com` in the list.

### Step 3: Install the Package

Install the package on the cluster:

```bash
vcf package install trivy-pkg \
  -n tkg-system \
  --package trivy-operator.fling.vsphere.vmware.com \
  --version 0.0.6
```

### Step 4: Verify Installation

Check the installation status:

```bash
vcf package installed list -n tkg-system

# Expected output:
# NAME                    PACKAGE-NAME                              PACKAGE-VERSION        STATUS
# trivy-pkg               trivy-operator.fling.vsphere.vmware.com   0.0.6                  Reconcile succeeded
```

Verify pods are running:

```bash
kubectl get pods -n trivy-operator

# Expected output:
# NAME                              READY   STATUS    RESTARTS   AGE
# trivy-operator-6475b58bc4-vqzhz   1/1     Running   0          6m6s
# trivy-server-0                    1/1     Running   0          6m6s
```

### Step 5: Cleanup (Optional)

If you want to clean up the test installation:

```bash
# Delete the package installation
vcf package installed delete -n tkg-system trivy-pkg

# Delete the package repository
vcf package repository delete vks-custom-packages -n tkg-system
```

## Part 4: Configuring Addon Resources on Supervisor

Once validated, we need to configure the Supervisor cluster to make this package available as an Addon that can be installed on VKS workload clusters.

### Step 1: Create AddonRepository

The `AddonRepository` resource tells the Supervisor where to find your package repository and which packages/versions to expose.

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
            "versions": ["0.0.6"]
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

**Key components:**
- **`package-offerings` annotation**: Specifies which packages and versions to expose
- **`imageURL`**: Points to your repository bundle in the registry
- **`targetRepositoryName`**: Name for the PackageRepository created on the Supervisor
- **`AddonRepositoryInstall`**: Triggers the installation of the repository

Apply the configuration:

```bash
kubectl apply -f supervisor-addonrepository.yaml
```

### Step 2: Verify Packages Are Available

After the AddonRepository is installed, verify that packages are available:

```bash
kubectl get pkg -n vmware-system-vks-public

# You should see:
# trivy-operator.fling.vsphere.vmware.com.0.0.6
```

### Step 3: Get Package UIDs

We need the UIDs of the PackageMetadata and Package resources for the owner references in the Addon resources:

```bash
# Get PackageMetadata UID
PACKAGE_METADATA_UID=$(kubectl get pkgm -n vmware-system-vks-public trivy-operator.fling.vsphere.vmware.com -o json | jq -r '.metadata.uid')
echo $PACKAGE_METADATA_UID

# Get Package UID
PACKAGE_UID=$(kubectl get pkg -n vmware-system-vks-public trivy-operator.fling.vsphere.vmware.com.0.0.6 -o json | jq -r '.metadata.uid')
echo $PACKAGE_UID
```

### Step 4: Create Addon and AddonRelease

The `Addon` resource represents the addon itself, while `AddonRelease` represents a specific version:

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
    uid: <PACKAGE_METADATA_UID>  # Replace with actual UID
spec:
  description: Trivy operator for container security scanning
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
    uid: <PACKAGE_UID>  # Replace with actual UID
spec:
  addonRef:
    name: trivy-operator
  package:
    refName: trivy-operator.fling.vsphere.vmware.com
    version: 0.0.6
  version: 0.0.6
```

**Important notes:**
- Replace `<PACKAGE_METADATA_UID>` and `<PACKAGE_UID>` with the actual UIDs from Step 3
- The `ownerReferences` ensure proper garbage collection
- The `AddonRelease` links a specific package version to the addon

Apply the configuration:

```bash
kubectl apply -f supervisor-addon.yaml
```

## Part 5: Installing Addon on VKS Workload Clusters

Now that the addon is configured on the Supervisor, you can install it on VKS workload clusters.

### Step 1: Create AddonInstall

The `AddonInstall` resource specifies which clusters should have the addon installed:

```yaml
apiVersion: addons.kubernetes.vmware.com/v1alpha1
kind: AddonInstall
metadata:
  name: cluster-trivy
  namespace: demo1  # Your vSphere namespace
spec:
  addonRef:
    name: trivy-operator
  clusters:
  - selector:
      matchLabels:
        cluster.x-k8s.io/cluster-name: workload-vsphere-vks2
```

**Key points:**
- **`namespace`**: The vSphere namespace where your VKS clusters are located
- **`addonRef.name`**: Must match the Addon name from Part 4
- **`clusters.selector`**: Uses cluster labels to select target clusters

Apply the configuration:

```bash
kubectl apply -f addon-install.yaml
```

### Step 2: Verify Installation

Once you deploy a VKS cluster named `workload-vsphere-vks2` in the `demo1` namespace, the Trivy Operator will be automatically installed.

Verify on the workload cluster:

```bash
# Connect to the workload cluster
kubectl get pods -n trivy-operator

# Check PackageInstall status
kubectl get packageinstall -n trivy-operator
```

## Best Practices and Tips

### 1. Version Management
- Use semantic versioning (e.g., 0.0.6, 1.0.0)
- Update the `package-offerings` annotation when adding new versions
- Keep older versions available for rollback scenarios

### 2. Namespace Configuration
- Always include Pod Security Admission labels
- Use consistent namespace naming across packages
- Consider namespace lifecycle management

### 3. Image Locking
- Always use `kbld` to lock image references
- This ensures reproducible deployments
- The `.imgpkg/images.yml` file tracks all images

### 4. Testing Workflow
1. Test locally with `kctrl dev` (if using local development)
2. Validate on a test VKS cluster
3. Configure on Supervisor
4. Deploy to production workload clusters

### 5. Registry Organization
- Use a consistent naming convention: `{registry}/{project}/{repo-name}:{version}`
- Tag repositories with semantic versions
- Keep repository bundles immutable

## Troubleshooting

### Package Installation Fails
- Check Pod Security Admission labels on namespace
- Verify image pull secrets are configured
- Review PackageInstall status: `kubectl describe packageinstall -n <namespace>`

### Addon Not Appearing
- Verify AddonRepository is installed: `kubectl get addonrepository -n vmware-system-vks-public`
- Check package offerings annotation matches available packages
- Ensure PackageMetadata and Package resources exist

### Images Not Pulling
- Verify registry authentication
- Check `.imgpkg/images.yml` for correct image references
- Ensure workload clusters have access to the registry

## Conclusion

This guide has walked you through the complete lifecycle of creating, packaging, and deploying applications on VKS using Carvel:

1. **Package Creation**: Convert Helm charts to Carvel packages
2. **Repository Building**: Create distributable package repositories
3. **Validation**: Test packages on VKS clusters before Supervisor configuration
4. **Supervisor Configuration**: Expose packages as Addons
5. **Workload Deployment**: Automatically install addons on VKS clusters

The Carvel toolchain provides a powerful, declarative approach to application distribution on Kubernetes, and VKS leverages this to provide a seamless experience for managing addons across multiple clusters.

For more information:
- [Carvel Documentation](https://carvel.dev/)
- [VMware Kubernetes Service Documentation](https://docs.vmware.com/)
- [Carvel GitHub Repository](https://github.com/carvel-dev)

---

**Author Bio**: [Your name and bio here]

**Tags**: #Kubernetes #Carvel #VKS #VMware #DevOps #CloudNative #ContainerOrchestration

