#!/usr/bin/env bash
# Lista los archivos de test de un grupo, uno por línea:
#   contraste → los que miden píxeles (textContrastGuideline, CustomMinimumContrastGuideline): solo en Mac, porque en Linux las
#               fuentes se dibujan distinto.
#   resto     → todos los demás: en Linux.
# Cada archivo cae siempre en uno de los dos, también los nuevos.
set -euo pipefail
export LC_ALL=C
cd "$(dirname "$0")/../.."

contraste() {
  grep -rlE '[cC]ontrastGuideline|dialog_contrast\.dart' test --include='*_test.dart' | sort
}

case "${1:-}" in
  contraste) contraste ;;
  resto) comm -23 <(find test -name '*_test.dart' | sort) <(contraste) ;;
  *) echo "Uso: $0 contraste|resto" >&2; exit 2 ;;
esac
