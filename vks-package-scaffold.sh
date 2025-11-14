#!/bin/bash

# This script is used to scaffold a new VKS Package.
# It creates the top level folders and files for a new VKS Package.
# It also creates the sample files for the VKS Package.
# It also checks if the required Carvel binaries are present.
# It also provides the sample commands for reference.

display_usage() { 
	echo "This script must be run with three arguments." 
	echo -e "\nUsage: $0 name-of-package version-details[x.y.z] registry-info" 
  echo -e "\nExample: ./vks-package-scaffold.sh argocd-package 0.8.0 projects.registry.vmware.com/vsphere-labs \n"
	} 

# if less than three arguments supplied, display usage 
	if [  $# -le 2 ] 
	then 
		display_usage
		exit 1
	fi

# Capture arguments
PACKAGE_NAME=$1
PACKAGE_VERSION=$2
REGISTRY=$3

# Validate registry parameter is not empty
if [ -z "$REGISTRY" ]
then
	echo "ERROR: Registry information must be provided."
	display_usage
	exit 1
fi 
 
# check whether user had supplied -h or --help . If yes display usage 
	if [[ ( $@ == "--help") ||  $@ == "-h" ]] 
	then 
		display_usage
		exit 0
	fi 

##################################################
#### Create the top level folders
##################################################
mkdir -p "$PACKAGE_NAME"
cd "$PACKAGE_NAME" || exit
mkdir -p distribution
mkdir -p config/_ytt_lib/bundle/config
mkdir -p config/_ytt_lib/bundle/config/overlays
mkdir -p config/_ytt_lib/bundle/config/upstream

##################################################
##### Create sample files
##################################################

##### Create config/config.yaml file #####
cat > config/config.yaml << EOF
#@ load("@ytt:library", "library")
#@ load("@ytt:template", "template")
#@ load("@ytt:data", "data")

#! export vendored $PACKAGE_NAME bundle as a var
#@ ${PACKAGE_NAME//-}_lib = library.get("bundle/config")

#! define a map for values to be passed to vendored $PACKAGE_NAME lib
#@ def ${PACKAGE_NAME//-}_values():
namespace: #@ data.values.namespace
#@ end

#! render yaml from vendored lib with data values
--- 
#@ template.replace(${PACKAGE_NAME//-}_lib.with_data_values(${PACKAGE_NAME//-}_values()).eval())
EOF

#### Create config/values.yaml file #####
cat > config/values.yaml << EOF
#@data/values
---
#! The namespace in which to deploy $PACKAGE_NAME.
namespace: $PACKAGE_NAME
EOF

#### Create overlay-namespace.yaml file #####
cat > distribution/sample-overlay-namespace.yaml << EOF
#@ load("@ytt:data", "data")
#@ load("@ytt:overlay", "overlay")

#@overlay/match by=overlay.subset({"kind":"Namespace", "metadata": {"name": "$PACKAGE_NAME"}})
---
apiVersion: v1
kind: Namespace
metadata:
  name: #@ data.values.namespace

#@overlay/match by=overlay.subset({"metadata": {"namespace": "$PACKAGE_NAME"}}), expects="0+"
---
metadata:
  namespace: #@ data.values.namespace

#@ crb=overlay.subset({"kind":"ClusterRoleBinding"})
#@ rb=overlay.subset({"kind":"RoleBinding"})
#@overlay/match by=overlay.or_op(crb, rb), expects="0+"
---
subjects:
#@overlay/match by=overlay.subset({"namespace": "$PACKAGE_NAME"})
- kind: ServiceAccount
  namespace: #@ data.values.namespace
EOF

#### Create top level package-build.yaml sample file #####
cat > package-build.yml << EOF
apiVersion: kctrl.carvel.dev/v1alpha1
kind: PackageBuild
metadata:
  creationTimestamp: null
  name: $PACKAGE_NAME.fling.vsphere.vmware.com
spec:
  release:
  - resource: {}
  template:
    spec:
      app:
        spec:
          deploy:
          - kapp: {}
          template:
          - ytt:
              paths:
              - ./config
          - kbld: {}
      export:
      - imgpkgBundle:
          image: $REGISTRY/$PACKAGE_NAME
          useKbldImagesLock: true
        includePaths:
        - ./config
EOF

#### Create top level package-resources.yaml sample file #####
cat > package-resources.yml << EOF
apiVersion: data.packaging.carvel.dev/v1alpha1
kind: Package
metadata:
  name: $PACKAGE_NAME.fling.vsphere.vmware.com.$PACKAGE_VERSION
spec:
  refName: $PACKAGE_NAME.fling.vsphere.vmware.com
  releasedAt: null
  template:
    spec:
      deploy:
      - kapp: {}
      fetch:
      - git: {}
      template:
      - ytt:
          paths:
          - ./config
      - kbld: {}
  valuesSchema:
    openAPIv3:
      properties:
        namespace:
          default: $PACKAGE_NAME
          description: The namespace in which to deploy $PACKAGE_NAME.
          type: string
      title: $PACKAGE_NAME.vsphere.vmware.com.$PACKAGE_VERSION values schema
  version: $PACKAGE_VERSION
---
apiVersion: data.packaging.carvel.dev/v1alpha1
kind: PackageMetadata
metadata:
  name: $PACKAGE_NAME.fling.vsphere.vmware.com
spec:
  categories:
  - K8s addon
  - VKS Package
  displayName: $PACKAGE_NAME
  iconSVGBase64: none
  longDescription: $PACKAGE_NAME is used to deploy instance of .....
  maintainers:
  - name: supervisor-services-labs.pdl@broadcom.com 
  providerName: VMware
  shortDescription: $PACKAGE_NAME is used to deploy ....
---
apiVersion: packaging.carvel.dev/v1alpha1
kind: PackageInstall
metadata:
# Uncomment the following line to enable local fetch
#  annotations:
#    kctrl.carvel.dev/local-fetch-0: .
  name: $PACKAGE_NAME
spec:
  packageRef:
    refName: $PACKAGE_NAME.fling.vsphere.vmware.com
    versionSelection:
      constraints: $PACKAGE_VERSION
      prereleases: {}
  serviceAccountName: $PACKAGE_NAME-sa
EOF

cat > distribution/sample-namespace.yaml << EOF
apiVersion: v1
kind: Namespace
metadata:
  name: $PACKAGE_NAME
  labels:
    pod-security.kubernetes.io/enforce: privileged
    pod-security.kubernetes.io/enforce-version: latest
    pod-security.kubernetes.io/audit: privileged
    pod-security.kubernetes.io/audit-version: latest
    pod-security.kubernetes.io/warn: privileged
    pod-security.kubernetes.io/warn-version: latest
---
EOF

##################################################
### Check if Carvel binaries are present
##################################################
if ! command -v kctrl &> /dev/null
then
    echo "CRITICAL :: kctrl could not be found in the PATH. Download and install the latest binary before proceeding."
fi
if ! command -v ytt &> /dev/null
then
    echo "CRITICAL :: ytt could not be found in the PATH. Download and install the latest binary before proceeding."
fi
if ! command -v imgpkg &> /dev/null
then
    echo "CRITICAL :: imgpkg could not be found in the PATH. Download and install the latest binary before proceeding."
fi
if ! command -v kbld &> /dev/null
then
    echo "CRITICAL :: kbld could not be found in the PATH. Download and install the latest binary before proceeding."
fi
if ! command -v kapp &> /dev/null
then
    echo "CRITICAL :: kapp could not be found in the PATH. Download and install the latest binary before proceeding."
fi

echo 
echo
echo "1. Download/Create your $PACKAGE_NAME product binaries, repositiories and other artifacts to the [[$PACKAGE_NAME/distribution]] folder."
echo
echo "2. Create, modify and update the Kubernetes manifest in the distrubution folder. Once the required Kubernetes manifest files are ready, please move all the YAML manifests to [[$PACKAGE_NAME/config/_ytt_lib/bundle/config/upstream]] folder."
echo
echo "3. Sample namespace modification YTT overlay is provided in the [[$PACKAGE_NAME/distribution/sample-overlay-namespace.yaml]] folder. Copy and modify as needed and move to [[$PACKAGE_NAME/config/_ytt_lib/bundle/config/overlays]] folder."
echo "   Create additional YTT overlays as needed and move to [[$PACKAGE_NAME/config/_ytt_lib/bundle/config/overlays]] folder.
echo "   Modify config/config.yaml and config/values.yaml files to include the additional YTT overlays.
echo
echo "4. Modify and update the config as needed. Once completed, use kctrl to create the required repositories and artifacts. kctrl will need write access to the $REGISTRY registry to upload the artifacts."
echo
echo "Sample commands provided for reference -"
echo "---"
echo "kctrl package init"
echo "kctrl package release --openapi-schema --version VERSION_NUMBER --build-ytt-validations"
