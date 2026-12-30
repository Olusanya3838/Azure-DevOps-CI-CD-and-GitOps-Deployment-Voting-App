# Azure DevOps CI/CD and GitOps Deployment – Voting App

## 1. Project Overview
<img width="1317" height="637" alt="image" src="https://github.com/user-attachments/assets/2d1e27b0-d9e7-4640-842d-393b61c1c35b" />

<img width="1356" height="674" alt="image" src="https://github.com/user-attachments/assets/22c6af48-be59-4160-ab81-6e7f821b6d7d" />


This project demonstrates the implementation of a CI/CD and GitOps workflow for the Example Voting App using Microsoft Azure DevOps, Docker, Azure Container Registry (ACR), Azure Kubernetes Service (AKS), and Argo CD.

The objective is to automate the process of building Docker images, pushing them to a container registry, updating Kubernetes deployment manifests, and deploying application changes through GitOps.

The project also documents the challenges encountered during implementation and the solutions applied.

## 2. Technologies Used

| Technology | Purpose |
|---|---|
| Azure DevOps | CI/CD pipeline automation |
| Azure Repos | Source code and Kubernetes manifest management |
| Ubuntu VM | Self-hosted Azure DevOps agent |
| Docker | Containerization |
| Azure Container Registry | Docker image storage |
| Azure Kubernetes Service | Container orchestration |
| Kubernetes | Deployment and service management |
| Argo CD | GitOps continuous delivery |
| PowerShell | Azure and Kubernetes administration |
| Bash | Automation scripts |

## 3. Project Architecture

The project follows this workflow:

```text
Developer
    |
    v
Azure Repos
    |
    v
Azure DevOps Pipeline
    |
    v
Docker Build
    |
    v
Azure Container Registry
    |
    v
Update Kubernetes Manifests
    |
    v
Commit and Push to Azure Repos
    |
    v
Argo CD Detects Git Changes
    |
    v
Azure Kubernetes Service (AKS)
    |
    v
Application Deployment
```

## 4. Infrastructure Configuration

The following Azure resources were used:

| Resource | Configuration |
|---|---|
| Resource Group | azurecicd |
| AKS Cluster | azuredevops |
| Azure Container Registry | jideazurecicd |
| ACR Login Server | jideazurecicd.azurecr.io |
| Agent Pool | azureagent |
| Agent Type | Self-hosted Ubuntu VM |
| Kubernetes Namespace | voting-app |
| Argo CD Namespace | argocd |

## 5. CI Pipeline Implementation

The CI pipeline was implemented using Azure DevOps YAML pipelines.

The Vote pipeline consists of three main stages.

### Stage 1: Build

Docker@2 was used to build the Vote application image.

Example configuration:

```yaml
- task: Docker@2
  displayName: Build an image
  inputs:
    containerRegistry: '$(dockerRegistryServiceConnection)'
    repository: '$(imageRepository)'
    command: 'build'
    Dockerfile: 'vote/Dockerfile'
    tags: '$(tag)'
```

### Stage 2: Push

The generated image was pushed to Azure Container Registry.

```yaml
- task: Docker@2
  displayName: Push an image
  inputs:
    containerRegistry: '$(dockerRegistryServiceConnection)'
    repository: '$(imageRepository)'
    command: 'push'
    tags: '$(tag)'
```

### Stage 3: Update Kubernetes Manifest

A Bash script was used to update the image reference in the Kubernetes deployment manifest.

Script location:

```text
Scripts/updatek8smanifest.sh
```

The script receives three arguments:

- Deployment name
- Image repository
- Image tag

The manifest is updated using:

```bash
sed -i "s|image:.*|image: jideazurecicd.azurecr.io/${IMAGE_REPOSITORY}:${IMAGE_TAG}|" "$MANIFEST"
```

The updated manifest is committed and pushed to the `main` branch.

The Git operations include:

```bash
git add "$MANIFEST"
git commit -m "Update ${DEPLOYMENT} image to ${IMAGE_TAG}"
git push origin HEAD:main
```

## 6. GitOps Implementation with Argo CD

Argo CD was installed in the AKS cluster in the `argocd` namespace.

The application was configured to monitor the Kubernetes manifests stored in Azure Repos.

The configuration includes:

- Source repository: Azure Repos.
- Manifest directory: `k8s-specifications`.
- Destination cluster: In-cluster AKS.
- Destination namespace: `voting-app`.
- Automated synchronization enabled.

When Azure DevOps updates and pushes a Kubernetes manifest, Argo CD detects the Git change and synchronizes the application with the desired state defined in the repository.

## 7. Challenges Encountered and Solutions

This section documents some of the most important troubleshooting exercises completed during the project.

### Challenge 1: Bash Script Line-Ending Errors

**Problem:**

The pipeline initially failed with errors such as:

```text
set: invalid option
$'\r': command not found
syntax error: unexpected end of file
```

**Cause:**

The Bash script contained Windows-style CRLF line endings, which caused problems when executed on the Ubuntu agent.

**Solution:**

A Bash task was added before the ShellScript task:

```yaml
- task: Bash@3
  displayName: Fix script line endings
  inputs:
    targetType: inline
    script: |
      sed -i 's/\r$//' Scripts/updatek8smanifest.sh
```

This converted the script to Unix-style line endings during pipeline execution.

### Challenge 2: Kubernetes Manifest Not Found

**Problem:**

The script could not locate the deployment manifest.

**Cause:**

The ShellScript task executed from the `Scripts` directory instead of the repository root.

**Solution:**

The following command was added to the script:

```bash
cd "$(dirname "$0")/.."
```

This ensured that relative paths pointed to the repository root.

### Challenge 3: Git Push Authentication Failure

**Problem:**

The pipeline successfully updated and committed the manifest but failed when pushing changes to Azure Repos.

Error:

```text
fatal: could not read Password
terminal prompts disabled
```

**Solution:**

Repository checkout was configured with persistent credentials:

```yaml
- checkout: self
  persistCredentials: true
```

The pipeline Build Service identity was also granted the Contribute permission on the repository.

### Challenge 4: Detached HEAD Git Push Error

**Problem:**

Git reported:

```text
fatal: You are not currently on a branch.
```

**Cause:**

Azure DevOps checked out the repository in detached HEAD state.

**Solution:**

Instead of using:

```bash
git push
```

The script was updated to use:

```bash
git push origin HEAD:main
```

This explicitly pushed the commit to the main branch.

### Challenge 5: Incorrect Docker Image Reference

**Problem:**

The Kubernetes manifest initially contained:

```yaml
image: votingapp:50
```

This did not include the ACR registry address.

**Solution:**

The update script was modified to generate the full image reference:

```yaml
image: jideazurecicd.azurecr.io/votingapp:51
```

This allowed Kubernetes to identify the correct registry and image repository.

### Challenge 6: ImagePullBackOff – ACR Authentication

**Problem:**

The Vote pod failed to pull its image.

Error:

```text
ImagePullBackOff
401 Unauthorized
failed to authorize
```

**Cause:**

The AKS kubelet managed identity did not have permission to pull images from the private ACR.

**Investigation:**

The kubelet identity was retrieved using:

```powershell
az aks show `
  --resource-group azurecicd `
  --name azuredevops `
  --query identityProfile.kubeletidentity.clientId `
  -o tsv
```

The identity was:

```text
3416486f-87fc-47e9-83a4-7c6416727161
```

Its role assignments were checked:

```powershell
az role assignment list `
  --assignee 3416486f-87fc-47e9-83a4-7c6416727161 `
  --scope $(az acr show --name jideazurecicd --query id -o tsv) `
  --output table
```

**Solution:**

The AcrPull role was assigned:

```powershell
az role assignment create `
  --assignee 3416486f-87fc-47e9-83a4-7c6416727161 `
  --role AcrPull `
  --scope $(az acr show --name jideazurecicd --query id -o tsv)
```

The Vote deployment was restarted:

```powershell
kubectl rollout restart deployment vote -n voting-app
```

The pod subsequently reached `Running` and `Healthy`.

### Challenge 7: Accessing the Application Without a Public IP

**Problem:**

The AKS node did not show an external IP address:

```text
INTERNAL-IP: 10.224.0.4
EXTERNAL-IP: <none>
```

The Vote service was configured as a NodePort:

```text
8080:31000/TCP
```

However, the application was not accessible using the previously used public IP.

**Solution:**

Kubernetes port forwarding was used instead of provisioning additional public infrastructure.

The first attempt used local port 8080, but that port was already occupied.

A different local port was selected:

```powershell
kubectl port-forward svc/vote 8085:8080 -n voting-app
```

The application was successfully accessed through:

```text
http://localhost:8085
```

This provided local browser access without creating another Azure networking resource.

## 8. Useful Kubernetes Commands

Check all application pods:

```powershell
kubectl get pods -n voting-app
```

Check services:

```powershell
kubectl get svc -n voting-app
```

Check deployments:

```powershell
kubectl get deployments -n voting-app
```

Check deployment image:

```powershell
kubectl get deployment vote -n voting-app -o jsonpath='{.spec.template.spec.containers[0].image}'
```

Restart a deployment:

```powershell
kubectl rollout restart deployment vote -n voting-app
```

Check rollout status:

```powershell
kubectl rollout status deployment vote -n voting-app
```

Access the Vote application locally:

```powershell
kubectl port-forward svc/vote 8085:8080 -n voting-app
```

Check Argo CD resources:

```powershell
kubectl get pods -n argocd
```

## 9. Current Project Status

**Completed: Vote service**

- [x] Azure DevOps CI pipeline configured.
- [x] Docker image successfully built.
- [x] Image pushed to Azure Container Registry.
- [x] Kubernetes manifest automatically updated.
- [x] Changes committed and pushed to Azure Repos.
- [x] Argo CD detected and synchronized the Git change.
- [x] ACR authentication issue resolved.
- [x] AKS Vote pod running and healthy.
- [x] Argo CD application showing Healthy and Synced.
- [x] Voting App accessible through local port forwarding.

**Pending:**

- [ ] Configure and complete the Result pipeline.
- [ ] Configure and complete the Worker pipeline.
- [ ] Verify all three pipelines and their image updates.
- [ ] Complete end-to-end application testing.
- [ ] Update final architecture and project screenshots.

## 10. Lessons Learned

This project provided practical experience in:

1. Building automated CI pipelines with Azure DevOps.
2. Building and pushing Docker images to ACR.
3. Using self-hosted Azure DevOps agents.
4. Automating Kubernetes manifest updates with Bash.
5. Managing Git authentication and repository permissions.
6. Understanding Kubernetes image-pull failures.
7. Configuring managed identity permissions with Azure RBAC.
8. Implementing GitOps using Argo CD.
9. Troubleshooting Kubernetes deployments and services.
10. Accessing Kubernetes applications using port forwarding.

## 11. Conclusion

This project demonstrates how CI/CD and GitOps can work together to automate application delivery on Azure Kubernetes Service.

The Vote service has successfully completed the workflow from Docker image creation to deployment and synchronization through Argo CD.

The next phase is to extend the same implementation to the Result and Worker services and complete the entire Voting App deployment.

---

**Project:** Azure DevOps CI/CD and GitOps – Voting App  
**Cloud Platform:** Microsoft Azure  
**Container Orchestration:** Kubernetes (AKS)  
**GitOps Tool:** Argo CD  
**Status:** Vote service completed; Result and Worker services pending.
