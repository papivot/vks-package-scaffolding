#!/bin/bash

display_usage() { 
	echo "This script must be run with two arguments." 
	echo -e "\nUsage: $0 name-of-repo name-of-package" 
    echo -e "\nExample: ./vks-package-repo.sh vks-package-repo argocd-operator\n"
} 

# if less than two arguments supplied, display usage 
	if [  $# -le 1 ] 
	then 
		display_usage
		exit 1
	fi

# Capture arguments
REPO_NAME=$1
PACKAGE_NAME=$2

# Validate arguments
if [ -z "$REPO_NAME" ] || [ -z "$PACKAGE_NAME" ]; then
	display_usage
	exit 1
fi

mkdir -p "$REPO_NAME"
mkdir -p "$REPO_NAME"/.imgpkg
mkdir -p "$REPO_NAME"/packages/"$PACKAGE_NAME".fling.vsphere.vmware.com
cp "$PACKAGE_NAME"/carvel-artifacts/packages/"$PACKAGE_NAME".fling.vsphere.vmware.com/metadata.yml "$REPO_NAME"/packages/"$PACKAGE_NAME".fling.vsphere.vmware.com/metadata.yml

# Extract version from package.yml and copy it with version as filename
PACKAGE_YML_PATH="$PACKAGE_NAME/carvel-artifacts/packages/$PACKAGE_NAME.fling.vsphere.vmware.com/package.yml"
if [ -f "$PACKAGE_YML_PATH" ]; then
	# Extract version from spec.version field
	# Try using yq if available, otherwise use grep/sed
	if command -v yq &> /dev/null; then
		VERSION=$(yq eval '.spec.version' "$PACKAGE_YML_PATH" 2>/dev/null)
	else
		# Fallback to grep: find version field (usually near the end of spec section)
		VERSION=$(grep -E "^\s+version:" "$PACKAGE_YML_PATH" | tail -1 | sed 's/.*version:[[:space:]]*//' | tr -d '"' | tr -d "'" | xargs)
	fi
	
	if [ -z "$VERSION" ]; then
		echo "ERROR: Could not extract version from $PACKAGE_YML_PATH"
		exit 1
	fi
	
	echo "INFO: Found package version: $VERSION"
	
	# Copy package.yml to versioned filename
	cp "$PACKAGE_YML_PATH" "$REPO_NAME/packages/$PACKAGE_NAME.fling.vsphere.vmware.com/$VERSION.yml"
	echo "INFO: Copied package.yml to $REPO_NAME/packages/$PACKAGE_NAME.fling.vsphere.vmware.com/$VERSION.yml"
else
	echo "ERROR: Package file not found: $PACKAGE_YML_PATH"
	exit 1
fi
if ! command -v kbld &> /dev/null
then
    echo "CRITICAL :: kbld could not be found in the PATH. Download and install the latest binary before proceeding."
fi  
if ! command -v imgpkg &> /dev/null
then
    echo "CRITICAL :: imgpkg could not be found in the PATH. Download and install the latest binary before proceeding."
fi

# Lock the images
kbld -f "$REPO_NAME"/packages/ --imgpkg-lock-output "$REPO_NAME"/.imgpkg/images.yml

echo 
echo
echo "Execute the following - to push the repository to the registry -"
echo "imgpkg push -b [[REGISTRY]]/$REPO_NAME:[VERSION] -f ./$REPO_NAME"
