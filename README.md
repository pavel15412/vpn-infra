# VPS Infrastructure (Ansible + Podman Quadlet)

Declarative, reproducible infrastructure-as-code for a single VPS running rootful Podman Quadlet services behind an isolated `nftables` firewall.

## Stack

- **Base OS (`base`, `firewall`):** Podman, Certbot, `nftables` (isolated `inet vps_firewall` table with systemd stop override to preserve Podman `netavark` rules), kernel tuning (`sysctl`: BBR, `ip_forward`, loose `rp_filter=2`), and auto-update timers.
- **MeTube (`metube`):** YouTube downloader + hardened Nginx (Alpine, TLS 1.3, secret URL prefix) running in an isolated bridge Podman pod with automatic Certbot reload.
- **sing-box (`sing-box`):** Proxy platform (`Network=host`) with optional `tun0` inbound (`10-tun.json`) and automatic Certbot reload.
- **AmneziaWG (`amneziawg`):** VPN server (`Network=host`) supporting two modes:
  - **Chained mode** (`amneziawg_via_singbox: true`): routes `wg0` traffic into `sing-box` `tun0` via policy-based routing (table `200`).
  - **Direct mode** (`amneziawg_via_singbox: false`): exits directly via host WAN using an isolated `inet amneziawg` `nftables` table (IPv4 masquerade + TCP MSS clamping).

## Repository Structure

```text
vps-infra/
├── ansible.cfg
├── inventory.yml
├── site.yml
├── group_vars/
│   └── vps/
│       ├── vars.yml                 # Feature flags, domains, ports, images
│       └── vault.yml                # Encrypted secrets (ansible-vault)
├── tasks/
│   ├── base.yml
│   ├── metube.yml
│   ├── sing-box.yml
│   └── amneziawg.yml
├── files/
│   ├── base/
│   │   ├── 99-vps-tuning.conf
│   │   └── nftables-override.conf
│   ├── metube/
│   │   ├── metube.network
│   │   └── metube-nginx.container
│   ├── sing-box/
│   │   ├── config.json              # Encrypted (ansible-vault), without tun-in
│   │   └── 10-tun.json              # Deployed only when chaining AmneziaWG
│   └── amneziawg/
│       ├── entrypoint.sh
│       └── wg0.conf                 # Encrypted (ansible-vault), without PostUp/PreDown
└── templates/
    ├── base/
    │   └── nftables.conf.j2
    ├── metube/
    │   ├── metube.pod.j2
    │   ├── metube.container.j2
    │   ├── metube-nginx.conf.j2
    │   └── reload-metube-nginx.sh.j2
    ├── sing-box/
    │   ├── sing-box.container.j2
    │   └── reload-sing-box.sh.j2
    └── amneziawg/
        ├── amneziawg.container.j2
        └── direct.nft.j2
```

## Prerequisites

1. **Ansible** installed on your control machine.
2. **SSH config** (`~/.ssh/config`) defining connection details (`HostName`, `User`, `Port`, `IdentityFile`) for the host alias in `inventory.yml`.
3. **Vault password file** at `~/.config/ansible/vps_vault_pass` (mode `0600`) for decrypting secrets.

## Configuration & Secrets

### Feature Flags (`group_vars/vps/vars.yml`)

| Variable | Description |
| --- | --- |
| `enable_metube` | Deploy or remove the MeTube pod, configs, and Certbot hook. |
| `metube_purge_downloads` | When `enable_metube: false`, also delete `metube_downloads_dir` (default: `false`). |
| `enable_singbox` | Deploy or remove `sing-box` and its Certbot hook. |
| `enable_amneziawg` | Deploy or remove `amneziawg`. |
| `amneziawg_via_singbox` | Route `wg0` through `sing-box` `tun0` (defaults to `enable_singbox and enable_amneziawg`). |

Firewall ports in `/etc/nftables.conf` are rendered dynamically from `vars.yml` and automatically opened/closed based on the enabled services.

### Encrypted Files (`ansible-vault`)

The following files are encrypted in Git:
- `group_vars/vps/vault.yml` (`metube_url_prefix`)
- `files/sing-box/config.json`
- `files/amneziawg/wg0.conf`

Edit them in place with:

```bash
ansible-vault edit group_vars/vps/vault.yml
ansible-vault edit files/sing-box/config.json
ansible-vault edit files/amneziawg/wg0.conf
```

## Usage

### Dry Run & Full Deployment

```bash
# Syntax check
ansible-playbook site.yml --syntax-check

# Dry run with diff
ansible-playbook site.yml --check

# Apply full configuration
ansible-playbook site.yml
```

### Targeted Runs (Tags)

Available tags: `base`, `firewall`, `metube`, `sing-box`, `amneziawg`.

```bash
# Update firewall rules only (validated with `nft -c -f` before applying)
ansible-playbook site.yml --tags firewall

# Deploy/update MeTube stack
ansible-playbook site.yml --tags metube

# Deploy/update VPN & proxy stack
ansible-playbook site.yml --tags sing-box,amneziawg
```

### Common Operations

```bash
# Switch AmneziaWG to direct exit mode (disables sing-box tun0)
ansible-playbook site.yml --tags sing-box,amneziawg,firewall -e amneziawg_via_singbox=false

# Remove MeTube and purge downloaded videos
ansible-playbook site.yml --tags metube,firewall -e enable_metube=false -e metube_purge_downloads=true
```