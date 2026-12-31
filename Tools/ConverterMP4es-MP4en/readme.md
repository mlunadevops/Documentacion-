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

**3.2) Instalacion de la app:**

```text
curl -fsSL https://raw.githubusercontent.com/mlunadevops/Documentacion-/refs/heads/main/Tools/ConverterMP4es-MP4en/scripts/install.sh | bash
```

```text
bash -c "$(curl -fsSL https://raw.githubusercontent.com/mlunadevops/Documentacion-/refs/heads/main/Tools/ConverterMP4es-MP4en/scripts/install.sh)"
```

**3.3) Correr la aplicacion:**

1.Recarga tu PATH (solo necesario esta primera vez en esta terminal):

```text
source ~/.bashrc
```

2. Copia tu video o audio en español (.mp4, .mkv, .mp3, .wav o .m4a) dentro de:

```text
/home/ste/doblaje/input
```

3. Ejecuta la app escribiendo:

```text
dub
```
