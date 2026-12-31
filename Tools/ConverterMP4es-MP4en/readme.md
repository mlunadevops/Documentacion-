# TECHNICAL LOG & AUTOMATION ENGINEERING GUIDE

## Convertidor MP3-MP4 español to MP3-MP4 ingles con subtitles
**CCNP Miguelangel Luna**

---

## CONTENIDOS:

| Case | Title | Description |
| :--- | :--- | :--- |
| **01** | [Claude & n8n AI Agents](./case-01-Google-Auth/) | Agentes Claude . |

[Herramientas Terraform](https://spacelift.io/blog/terraform-tools)

## 1. Introduction and Theoretical Framework

**pyATS =** The infrastructure 

## 2. Topology and BGP Neighbor Establishment

![BGP WEIGTH](images/01Topologia.jpg)

## 3. IMPLEMENTATION:

**3.1) Instalar LXC:** Instala el contenedor en Proxmox.

```text
bash -c "$(curl -fsSL https://raw.githubusercontent.com/mlunadevops/IA/refs/heads/main/01Infra-Assistant/scripts/01lxcreation.sh)"
```

**3.2) Instalar y configurar el virtual enviroment doblaje:**

```text
bash -c "$(curl -fsSL https://raw.githubusercontent.com/mlunadevops/Documentacion-/refs/heads/main/Tools/ConverterMP4es-MP4en/scripts/setupdoblaje.sh)"
```



**3.3) Script de procesamiento:**

```text
mkdir -p ~/dub-src && cd ~/dub-src
curl -fsSL -o setupdoblaje.sh https://raw.githubusercontent.com/mlunadevops/Documentacion-/refs/heads/main/Tools/ConverterMP4es-MP4en/scripts/setupdoblaje.sh
curl -fsSL -o doblaje.py       https://raw.githubusercontent.com/mlunadevops/Documentacion-/refs/heads/main/Tools/ConverterMP4es-MP4en/scripts/doblaje.py
curl -fsSL -o converter.sh     https://raw.githubusercontent.com/mlunadevops/Documentacion-/refs/heads/main/Tools/ConverterMP4es-MP4en/scripts/converter.sh
chmod +x setupdoblaje.sh converter.sh
```


**3.4) Correr la aplicacion:**

```text
bash -c "$(curl -fsSL https://raw.githubusercontent.com/mlunadevops/Documentacion-/refs/heads/main/Tools/ConverterMP4es-MP4en/scripts/converter.sh)"
```
