# Contributing to Godot MCP

Thank you for your interest in contributing to **Godot MCP**! This project provides the Universal Model Context Protocol (MCP) server and live Godot Editor Plugin, empowering AI coding agents to control the Godot engine with typed MCP tools.

---

## 🏛 Architecture Overview

The repository consists of two seamlessly integrated layers:

1. **Godot Editor Plugin**: `addons/godot_ai/` holds the WebSocket layer, editor
   handlers and runtime capture. It is the only copy of the plugin.
2. **Python MCP Server**: `src/godot_ai/` holds the tools, transport, security
   capabilities and bridge.

---

## 🚀 Development Setup

### Prerequisites
- **Python**: 3.11 – 3.14
- **Astral uv** (recommended): `curl -LsSf https://astral.sh/uv/install.sh | sh` (or `winget install astral-sh.uv`)
- **Godot Engine**: 4.1 through 4.7+
- **Git**

### Clone and Environment

**macOS / Linux:**
```bash
git clone https://github.com/<your-org-or-username>/godot-mcp.git
cd godot-mcp
uv sync --extra dev
source .venv/bin/activate
```

**Windows (PowerShell):**
```powershell
git clone https://github.com/<your-org-or-username>/godot-mcp.git
cd "godot-mcp"
uv sync --extra dev
.venv\Scripts\Activate.ps1
```

---

## 🧪 Testing & Validation

Before opening a pull request, ensure all gates and test suites pass:

### 1. Unit & Integration Tests
```bash
# Run full test suite with xdist parallelization
pytest -n auto -v
```

### 2. Code Quality & Linting
```bash
# Check Python code formatting and linting
ruff check src/ tests/
ruff format --check src/ tests/
```

---

## 🛠 Adding or Changing Tools

See [docs/tool-surface.md](docs/tool-surface.md).

---

## 📬 Pull Request Guidelines

1. Create a feature branch: `git checkout -b feat/your-feature-name`
2. Keep commits atomic, descriptive, and formatted according to [Conventional Commits](https://www.conventionalcommits.org/).
3. Ensure CI passes on all matrices (Ubuntu, Windows, macOS across Python 3.11-3.14).
4. Include test coverage for any new features or bug fixes.
