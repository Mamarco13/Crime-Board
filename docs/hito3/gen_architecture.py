# -*- coding: utf-8 -*-
"""Genera el diagrama de la infraestructura AWS del Hito 3 (SVG)."""
import html
import os

W, H = 1800, 1180
FONT = "Segoe UI, Segoe UI Emoji, Arial, Helvetica, sans-serif"

parts = []


def add(s):
    parts.append(s)


CLIENTS = ("#E8F1FC", "#1565C0")
EDGE = ("#FFF4E5", "#E65100")
SERVICE = ("#E7F6EC", "#2E7D32")
DATA = ("#F6EAF8", "#6A1B9A")
STATE = ("#ECEFF1", "#455A64")
SEC = ("#FDECF2", "#AD1457")
INK = "#22313F"
MUTED = "#5A6B7B"


def esc(s):
    return html.escape(s, quote=True)


def box(x, y, w, h, title, sublines, palette, r=10, tsize=17, ssize=12.5):
    fill, stroke = palette
    add(
        f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" ry="{r}" '
        f'fill="{fill}" stroke="{stroke}" stroke-width="2"/>'
    )
    cx = x + w / 2
    n = len(sublines)
    block = tsize + (n * (ssize + 5) if n else 0)
    ty = y + h / 2 - block / 2 + tsize * 0.85
    add(
        f'<text x="{cx}" y="{ty:.1f}" text-anchor="middle" font-family="{FONT}" '
        f'font-size="{tsize}" font-weight="700" fill="{INK}">{esc(title)}</text>'
    )
    for i, ln in enumerate(sublines):
        ly = ty + tsize * 0.55 + (i + 1) * (ssize + 5)
        add(
            f'<text x="{cx}" y="{ly:.1f}" text-anchor="middle" font-family="{FONT}" '
            f'font-size="{ssize}" fill="{MUTED}">{esc(ln)}</text>'
        )


def band(x, y, w, h, label, num):
    add(
        f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="14" ry="14" '
        f'fill="#FFFFFF" stroke="#D6DEE6" stroke-width="1.4" stroke-dasharray="7 5"/>'
    )
    add(
        f'<text x="{x+16}" y="{y+23}" font-family="{FONT}" font-size="12.5" '
        f'font-weight="700" fill="#8A9AA8" letter-spacing="1.4">{esc(num)} · {esc(label.upper())}</text>'
    )


def label(x, y, text, color=INK, size=12.5, anchor="middle", weight="600"):
    tw = len(text) * size * 0.56
    if anchor == "middle":
        bx = x - tw / 2 - 5
    elif anchor == "start":
        bx = x - 5
    else:
        bx = x - tw - 5
    add(
        f'<rect x="{bx:.1f}" y="{y-size*0.95:.1f}" width="{tw+10:.1f}" '
        f'height="{size*1.5:.1f}" rx="4" fill="#FFFFFF" fill-opacity="0.94"/>'
    )
    add(
        f'<text x="{x}" y="{y}" text-anchor="{anchor}" font-family="{FONT}" '
        f'font-size="{size}" font-weight="{weight}" fill="{color}">{esc(text)}</text>'
    )


def edge(x1, y1, x2, y2, text="", dashed=False, color="#455A64", ty=None, tx=None, anchor="middle"):
    dash = ' stroke-dasharray="8 6"' if dashed else ""
    marker = "arrowD" if dashed else "arrowS"
    add(
        f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{color}" '
        f'stroke-width="2"{dash} marker-end="url(#{marker})"/>'
    )
    if text:
        mx = tx if tx is not None else (x1 + x2) / 2
        my = ty if ty is not None else (y1 + y2) / 2 + 4
        label(mx, my, text, color=color, anchor=anchor)


def polyline(points, color="#E65100", dashed=True, marker=False):
    dash = ' stroke-dasharray="8 6"' if dashed else ""
    d = " ".join(f"{x},{y}" for x, y in points)
    m = ' marker-end="url(#arrowD)"' if marker else ""
    add(f'<polyline points="{d}" fill="none" stroke="{color}" stroke-width="2"{dash}{m}/>')


add(
    f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" '
    f'viewBox="0 0 {W} {H}" font-family="{FONT}">'
)
add(
    '<defs>'
    '<marker id="arrowS" markerWidth="11" markerHeight="11" refX="9" refY="3.5" '
    'orient="auto" markerUnits="strokeWidth">'
    '<path d="M0,0 L9,3.5 L0,7 z" fill="#455A64"/></marker>'
    '<marker id="arrowD" markerWidth="11" markerHeight="11" refX="9" refY="3.5" '
    'orient="auto" markerUnits="strokeWidth">'
    '<path d="M0,0 L9,3.5 L0,7 z" fill="#AD1457"/></marker>'
    "</defs>"
)
add(f'<rect x="0" y="0" width="{W}" height="{H}" fill="#FFFFFF"/>')

# Título
add(
    f'<text x="90" y="58" font-family="{FONT}" font-size="30" font-weight="800" '
    f'fill="{INK}">OpenCrime — Infraestructura AWS del Hito 3</text>'
)
add(
    f'<text x="90" y="90" font-family="{FONT}" font-size="15.5" fill="{MUTED}">'
    f'Terraform modular · VPC + EC2 + EBS + Secrets Manager · estado remoto S3 · eu-west-1</text>'
)

# Leyenda
add('<rect x="1280" y="26" width="440" height="82" rx="10" fill="#F8FAFC" stroke="#D6DEE6"/>')
add(
    f'<line x1="1304" y1="54" x2="1362" y2="54" stroke="#455A64" stroke-width="2.4" '
    f'marker-end="url(#arrowS)"/>'
)
add(f'<text x="1374" y="58" font-family="{FONT}" font-size="13" fill="{INK}">HTTP / AWS API / Docker</text>')
add(
    f'<text x="1304" y="91" font-family="{FONT}" font-size="12.5" fill="{MUTED}">'
    f'Sin puertos administrativos abiertos a Internet</text>'
)

# Bandas
band(80, 125, 1640, 180, "Operador y entrega", "1")
band(80, 335, 1640, 560, "AWS · VPC 10.42.0.0/16 · eu-west-1", "2")
band(80, 925, 1640, 190, "Servicios de plataforma fuera de la VPC", "3")

# Operador
box(
    130, 160, 470, 110,
    "Operador / Terraform CLI",
    ["terraform init · plan · apply · destroy", "IP del operador /32"],
    CLIENTS, tsize=17, ssize=12.5,
)
box(
    760, 160, 420, 110,
    "GitHub · CI del Hito 2",
    ["Imágenes inmutables en GHCR", "level-management : sha-eb9556e"],
    CLIENTS, tsize=17, ssize=12.5,
)
box(
    1330, 160, 340, 110,
    "Presupuesto AWS",
    ["Zero-Spend Budget · 1 USD", "Gasto real tras teardown: 0,00 USD"],
    EDGE, tsize=16, ssize=12.5,
)

# VPC
add(
    '<rect x="110" y="370" width="1580" height="500" rx="12" fill="#F7FBFF" '
    'stroke="#90CAF9" stroke-width="1.6"/>'
)
add(
    f'<text x="132" y="398" font-family="{FONT}" font-size="13" font-weight="700" '
    f'fill="#1565C0">VPC 10.42.0.0/16 · DNS hostnames · sin SSH</text>'
)

# Subred pública
add(
    '<rect x="135" y="420" width="865" height="415" rx="10" fill="#FFFFFF" '
    'stroke="#BBDEFB" stroke-width="1.4" stroke-dasharray="6 4"/>'
)
add(
    f'<text x="155" y="446" font-family="{FONT}" font-size="12.5" font-weight="700" '
    f'fill="#1565C0">SUBRED PÚBLICA · 10.42.10.0/24 · eu-west-1a · 0.0.0.0/0 → IGW</text>'
)

box(
    165, 470, 360, 150,
    "Security Group app",
    ["Ingress 8000-8004 solo /32", "Sin 22/SSH · Egress GHCR/SSM"],
    SEC, tsize=16, ssize=12,
)
box(
    570, 470, 395, 150,
    "EC2 t3.micro · Amazon Linux 2023",
    ["Docker 25 + Compose v2 · no-root", "SSM Agent · IMDSv2 · sin key pair"],
    SERVICE, tsize=15, ssize=12,
)
box(
    570, 655, 340, 145,
    "Contenedores",
    ["5 microservicios + PostgreSQL + Redis", "imágenes de GHCR (Hito 2)"],
    SERVICE, tsize=15, ssize=12,
)
box(
    165, 655, 360, 145,
    "EBS gp3 · 8 GiB · cifrado",
    ["/dev/sdf → /srv/opencrime-data", "ext4 · montaje por UUID"],
    DATA, tsize=15, ssize=12,
)

# Subredes privadas
add(
    '<rect x="1030" y="420" width="630" height="240" rx="10" fill="#FFFFFF" '
    'stroke="#BBDEFB" stroke-width="1.4" stroke-dasharray="6 4"/>'
)
add(
    f'<text x="1050" y="446" font-family="{FONT}" font-size="12.5" font-weight="700" '
    f'fill="#1565C0">SUBREDES PRIVADAS · sin NAT (coste cero)</text>'
)
box(
    1055, 470, 275, 150,
    "10.42.20.0/24",
    ["eu-west-1a", "Reservada RDS/ElastiCache", "Sin ruta a Internet"],
    STATE, tsize=15, ssize=12,
)
box(
    1355, 470, 275, 150,
    "10.42.21.0/24",
    ["eu-west-1b", "Reservada RDS/ElastiCache", "Sin ruta a Internet"],
    STATE, tsize=15, ssize=12,
)

# Plataforma
box(
    110, 955, 390, 130,
    "S3 · estado remoto",
    ["crime-board-tfstate-* · versionado", "AES256 · bloqueo público · lockfile"],
    STATE, tsize=16, ssize=12,
)
box(
    540, 955, 460, 130,
    "Secrets Manager + IAM",
    ["Secreto app (PostgreSQL, Redis, JWT)", "Rol EC2: solo GetSecretValue + SSM"],
    SEC, tsize=16, ssize=12,
)
box(
    1040, 955, 680, 130,
    "SSM Session Manager",
    ["Administración sin abrir el puerto 22", "Canal saliente desde el agente SSM"],
    EDGE, tsize=16, ssize=12,
)

# Conexiones
edge(600, 270, 765, 470, "terraform apply / destroy", color="#1565C0", ty=326)
edge(970, 270, 900, 470, "pull GHCR", dashed=True, color="#1565C0", ty=350, tx=1002)
edge(525, 545, 570, 545, "ingress /32", color="#AD1457", ty=530, tx=547)
edge(770, 620, 770, 655, "docker run", color="#2E7D32", ty=640, tx=808)
edge(600, 620, 500, 655, "attach", color="#6A1B9A", ty=642, tx=540)
edge(950, 620, 950, 955, "GetSecretValue", color="#AD1457", ty=800, tx=1000)

# SSM: canal saliente por el hueco entre subred pública y privada.
polyline([(965, 490), (1005, 490), (1005, 920), (1380, 920), (1380, 955)], color="#E65100", marker=True)
label(1130, 905, "SSM (saliente)", color="#E65100", size=12)

label(
    900, 1145,
    "Fuera del alcance del Hito 3: NAT Gateway, RDS gestionado, ALB/API Gateway, TLS y backups automatizados.",
    color="#8A4B08", size=12,
)

add("</svg>")

out_dir = os.path.dirname(os.path.abspath(__file__))
svg_path = os.path.join(out_dir, "architecture.svg")
with open(svg_path, "w", encoding="utf-8") as f:
    f.write("\n".join(parts))
print("SVG escrito en:", svg_path)
