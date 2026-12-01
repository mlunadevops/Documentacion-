# TECHNICAL LOG & AUTOMATION ENGINEERING GUIDE

## Infrastructure as Code with Terraform (GSP750)
**CCNP Miguelangel Luna**

---

## CONTENIDOS:

| Case | Title | Description |
| :--- | :--- | :--- |
| **01** | [Claude & n8n AI Agents](./case-01-Google-Auth/) | Agentes Claude . |

[Google](https://www.google.com)

## 1. Introduction and Theoretical Framework

**Iac:** is the process of **managing infrastructure in a file or files** rather than manually configuring resources in a user interface. **A resource** in this instance is any piece of infrastructure in a given environment, such as a VM, security group, network interface, etc.

**Scope** - Confirm what resources need to be created for a given project.
**Author** - Create the configuration file in HCL based on the **scoped parameters**.
**Initialize** - **Run terraform init** in the project directory with the configuration files. This downloads the correct provider plug-ins for the project.
**Plan & Apply** - Run terraform plan to verify creation process and then **terraform apply** to create real resources as well as the state file that compares future changes in your configuration files to what actually exists in your deployment environment.

## 2. Topology and BGP Neighbor Establishment

![BGP WEIGTH](images/01Topologia.jpg)

## 3. IMPLEMENTATION:

## Install Terraform

**Parts 1 and 2:** Create a Python virtual environment (venv).
We are going to create an "isolated space" to install pyATS without affecting the VM's base system.

**3.1) Install Terraform:**

```text
cat <<'EOF' > ~/.customize_environment
# Set up HashiCorp repository and install Terraform
wget -O - https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(grep -oP '(?<=UBUNTU_CODENAME=).*' /etc/os-release || lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
sudo apt update && sudo apt install -y terraform
EOF
bash ~/.customize_environment
```

**3.2) To verify that Terraform has been installed correctly, run:**

```text
terraform --version
```

##  Task 1. Build infrastructure

**Part 3:** Use the pyATS Testing Library

**3.1) Create the main.tf file**

```text
touch main.tf
```
**3.2) In the Editor, add the following content to the main.tf file.**

```text
terraform {
  required_providers {
    google = {
      source = "hashicorp/google"
      version = "3.5.0"
    }
  }
}

provider "google" {

  project = "PROJECT ID"
  region  = "REGION"
  zone    = "ZONE"
}

resource "google_compute_network" "vpc_network" {
  name = "terraform-network"
}
```






