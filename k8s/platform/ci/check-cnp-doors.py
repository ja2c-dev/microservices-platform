#!/usr/bin/env python3
"""check-cnp-doors.py — ZT-40 / G0-G1: auditor de "puertas" en políticas Cilium.

Falla (exit 1) si alguna CiliumNetworkPolicy / CiliumClusterwideNetworkPolicy
del árbol k8s/ contiene, fuera del fichero oficial de sondas o sin entrada en
el allowlist justificada:

  * Entidades sensibles en fromEntities/toEntities:
      host, remote-node, world, cluster
  * CIDR link-local 169.254.0.0/16 (fromCIDRSet/toCIDRSet o texto suelto)
  * Puertos envoy 15001/15008 usados como puerta de política
  * Literales ANY-PEER en el YAML
  * Ficheros cuyo nombre contiene 'required-from-enrollment'

Excepciones:
  * El directorio config/host-doors-bootstrap/ es la única fuente
    autorizada de puertas host/remote-node de nodo (sondas kubelet,
    webhook-apiserver-via-host, port-forward del operador, egress a host).
  * platform/ci/doors-allowlist.yaml justifica el resto (edge ingress,
    forward DNS, entradas transitorias `pending:` hasta su tarea).

Requisitos: Python 3.9+, PyYAML (`pip install pyyaml`).
Uso:  python k8s/platform/ci/check-cnp-doors.py [--root DIR] [--verbose]
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

try:
    import yaml
except ImportError:  # pragma: no cover
    sys.stderr.write(
        "ERROR: falta PyYAML. Instala con `pip install pyyaml` "
        "(o en CI: python -m pip install pyyaml).\n"
    )
    sys.exit(2)

# --- Configuración -----------------------------------------------------------

ROOT = Path(__file__).resolve().parents[3]          # .../k8s/platform/ci/ -> repo
DEFAULT_SCAN = ROOT / "k8s"
ALLOWLIST = ROOT / "k8s" / "platform" / "ci" / "doors-allowlist.yaml"
PROBE_DIR = "k8s/platform/config/host-doors-bootstrap/"  # única fuente de puertas host

SENSITIVE_ENTITIES = {"host", "remote-node", "world", "cluster"}
FORBIDDEN_PORTS = {"15001", "15008"}                # puertos envoy (bypass)
FORBIDDEN_FILENAME = "required-from-enrollment"
LINK_LOCAL_RE = re.compile(r"\b169\.254\.")
ANYPEER_RE = re.compile(r"\bANY-PEER\b")

POLICY_KINDS = {"CiliumNetworkPolicy", "CiliumClusterwideNetworkPolicy"}


def iter_yaml_docs(path: Path):
    """Genera documentos YAML de un fichero multi-doc, tolerando errores."""
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError as exc:
        yield None, f"no se pudo leer: {exc}"
        return
    try:
        yield from ((doc, None) for doc in yaml.safe_load_all(text))
    except yaml.YAMLError as exc:
        yield None, f"YAML inválido: {exc}"


def rule_ports(rule: dict) -> set[str]:
    """Puertos declarados en un bloque ingress/egress (toPorts[].ports[].port)."""
    ports: set[str] = set()
    for tp in rule.get("toPorts") or []:
        for p in tp.get("ports") or []:
            if "port" in p:
                ports.add(str(p["port"]))
    return ports


def entities_of(rule: dict, key: str) -> list[str]:
    return [str(e) for e in rule.get(key) or []]


def cidrs_of(rule: dict, key: str) -> list[str]:
    return [str(c) for c in rule.get(key) or []]


def load_allowlist(path: Path) -> dict:
    """Carga entries -> {(basename, entity): entry}. entity='*' cubre todas."""
    if not path.is_file():
        return {}
    data = yaml.safe_load(path.read_text(encoding="utf-8")) or {}
    out = {}
    for e in data.get("entries") or []:
        out[(str(e.get("file", "")), str(e.get("entity", "")))] = e
    return out


def allowlisted(allow: dict, basename: str, entity: str, ports: set[str]) -> bool:
    for key in ((basename, entity), (basename, "*")):
        entry = allow.get(key)
        if not entry:
            continue
        allowed_ports = entry.get("ports")
        if allowed_ports is None or ports <= {str(p) for p in allowed_ports}:
            return True
    return False


def scan_file(path: Path, allow: dict, verbose: bool) -> tuple[list[str], list[str]]:
    """Devuelve (fallos, hallazgos-exentos) para un fichero YAML."""
    rel = path.resolve().relative_to(ROOT).as_posix()
    base = path.name
    fails: list[str] = []
    exempt: list[str] = []

    # Puerta prohibida por nombre de fichero (legado del enrollment)
    if FORBIDDEN_FILENAME in base:
        fails.append(f"{rel}: nombre de fichero prohibido ({FORBIDDEN_FILENAME})")

    raw = path.read_text(encoding="utf-8", errors="replace")
    # Patrones texto solo en líneas NO comentario (los comentarios pueden
    # mencionar los términos, p.ej. documentación).
    code = "\n".join(l for l in raw.splitlines() if not l.lstrip().startswith("#"))
    if ANYPEER_RE.search(code):
        fails.append(f"{rel}: literal ANY-PEER")
    if LINK_LOCAL_RE.search(code):
        fails.append(f"{rel}: CIDR link-local 169.254.x.x")

    for doc, err in iter_yaml_docs(path):
        if err:
            fails.append(f"{rel}: {err}")
            continue
        if not isinstance(doc, dict) or doc.get("kind") not in POLICY_KINDS:
            continue
        name = (doc.get("metadata") or {}).get("name", "?")
        spec = doc.get("spec") or {}

        for direction, key_entity, key_cidr in (
            ("ingress", "fromEntities", "fromCIDRSet"),
            ("egress", "toEntities", "toCIDRSet"),
        ):
            for rule in spec.get(direction) or []:
                if not isinstance(rule, dict):
                    continue
                ports = rule_ports(rule)
                bad_ports = ports & FORBIDDEN_PORTS
                if bad_ports:
                    fails.append(
                        f"{rel}: {name} {direction}: puertos envoy prohibidos "
                        f"{sorted(bad_ports)}"
                    )
                for cidr in cidrs_of(rule, key_cidr):
                    if LINK_LOCAL_RE.search(cidr):
                        fails.append(f"{rel}: {name} {direction}: CIDR {cidr}")
                for ent in entities_of(rule, key_entity):
                    if ent not in SENSITIVE_ENTITIES:
                        continue
                    ptxt = f":{','.join(sorted(ports))}" if ports else ""
                    msg = f"{rel}: {name} {direction}: {ent}{ptxt}"
                    if rel.startswith(PROBE_DIR) and ent in {"host", "remote-node"}:
                        exempt.append(f"{msg}  [sonda-oficial]")
                    elif allowlisted(allow, base, ent, ports):
                        exempt.append(f"{msg}  [allowlist]")
                    else:
                        fails.append(msg)
    return fails, exempt


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--root", type=Path, default=DEFAULT_SCAN,
                    help="Directorio a escanear (default: k8s/)")
    ap.add_argument("--verbose", "-v", action="store_true",
                    help="Muestra también los hallazgos exentos")
    args = ap.parse_args()

    allow = load_allowlist(ALLOWLIST)
    fails: list[str] = []
    exempts: list[str] = []
    n_files = 0
    for path in sorted(args.root.rglob("*.y*ml")):
        if not path.is_file():
            continue
        n_files += 1
        f, e = scan_file(path, allow, args.verbose)
        fails.extend(f)
        exempts.extend(e)

    if args.verbose:
        for line in exempts:
            print(f"EXENTO   {line}")
    for line in fails:
        print(f"FAIL     {line}")
    print(
        f"\n{len(fails)} fallo(s), {len(exempts)} puerta(s) exenta(s), "
        f"{n_files} ficheros escaneados."
    )
    if fails:
        print(
            "Cada puerta debe vivir en host-doors-bootstrap/ o tener una\n"
            "entrada justificada en platform/ci/doors-allowlist.yaml."
        )
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
