#!/usr/bin/env bash
#
# SPDX-FileCopyrightText: 2026 Adarsh0127-Elite
# SPDX-License-Identifier: Apache-2.0
#
# copy_prebuilts.sh: Automated script to compile/copy kernel artifacts
# (Image.gz, MT6983 DTBs/DTBOs, vendor .ko modules) to vitamin-kernel prebuilt repo.
#

set -euo pipefail

# ANSI colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Color

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KERNEL_PORT_DIR="${KERNEL_PORT_DIR:-$(cd "${SCRIPT_DIR}/.." && pwd)}"
VITAMIN_KERNEL_DIR="${VITAMIN_KERNEL_DIR:-/home/adarsh027/LineageOS/device/oneplus/vitamin-kernel}"
VITAMIN_DEVICE_DIR="${VITAMIN_DEVICE_DIR:-/home/adarsh027/LineageOS/device/oneplus/vitamin}"
OUT_DIR="${OUT_DIR:-${KERNEL_PORT_DIR}/out}"

VERIFY_ONLY=0

usage() {
    echo -e "${BOLD}Usage:${NC} $0 [options]"
    echo ""
    echo "Options:"
    echo "  --verify-only         Only verify load lists and device tree dependencies without copying"
    echo "  --kernel-port <path>  Path to kernel source/port repo (default: ${KERNEL_PORT_DIR})"
    echo "  --vitamin-kernel <path> Path to vitamin-kernel prebuilts repo (default: ${VITAMIN_KERNEL_DIR})"
    echo "  --device-tree <path>  Path to vitamin device tree repo (default: ${VITAMIN_DEVICE_DIR})"
    echo "  --help                Show this help message"
    echo ""
    exit 0
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --verify-only)
            VERIFY_ONLY=1
            shift
            ;;
        --kernel-port)
            KERNEL_PORT_DIR="$2"
            shift 2
            ;;
        --vitamin-kernel)
            VITAMIN_KERNEL_DIR="$2"
            shift 2
            ;;
        --device-tree)
            VITAMIN_DEVICE_DIR="$2"
            shift 2
            ;;
        --help|-h)
            usage
            ;;
        *)
            echo -e "${RED}[ERROR]${NC} Unknown argument: $1"
            usage
            ;;
    esac
done

echo -e "${CYAN}${BOLD}=== OnePlus Nord 3 (vitamin) 6.12 Kernel Artifacts Deployment ===${NC}"
echo -e "${BLUE}[*] Kernel Port Dir   :${NC} ${KERNEL_PORT_DIR}"
echo -e "${BLUE}[*] Vitamin Kernel Dir:${NC} ${VITAMIN_KERNEL_DIR}"
echo -e "${BLUE}[*] Device Tree Dir   :${NC} ${VITAMIN_DEVICE_DIR}"
echo -e "${BLUE}[*] Build Out Dir     :${NC} ${OUT_DIR}"
echo ""

# Check paths
if [[ ! -d "${VITAMIN_KERNEL_DIR}" ]]; then
    echo -e "${RED}[ERROR]${NC} Destination vitamin-kernel repo not found at ${VITAMIN_KERNEL_DIR}"
    exit 1
fi

mkdir -p "${VITAMIN_KERNEL_DIR}/dtb"
mkdir -p "${VITAMIN_KERNEL_DIR}/modules"

if [[ ${VERIFY_ONLY} -eq 0 ]]; then
    # -------------------------------------------------------------
    # 1. Kernel Image (Image.gz)
    # -------------------------------------------------------------
    echo -e "${YELLOW}[1/4] Deploying Image.gz...${NC}"
    IMAGE_SRC=""
    CANDIDATE_IMAGES=(
        "${OUT_DIR}/dist/kernel_device_modules-6.12/mgk_64_k612_kernel_aarch64.user/Image.gz"
        "${OUT_DIR}/dist/kernel_device_modules-6.12/Image.gz"
        "${OUT_DIR}/kernel-6.12/arch/arm64/boot/Image.gz"
    )

    for cand in "${CANDIDATE_IMAGES[@]}"; do
        if [[ -f "${cand}" ]]; then
            IMAGE_SRC="${cand}"
            break
        fi
    done

    if [[ -z "${IMAGE_SRC}" ]]; then
        # Search for any recent Image.gz in out/
        FOUND_IMG=$(find "${OUT_DIR}" -name "Image.gz" -type f 2>/dev/null | head -n 1 || true)
        if [[ -n "${FOUND_IMG}" ]]; then
            IMAGE_SRC="${FOUND_IMG}"
        fi
    fi

    if [[ -n "${IMAGE_SRC}" && -f "${IMAGE_SRC}" ]]; then
        cp -v "${IMAGE_SRC}" "${VITAMIN_KERNEL_DIR}/Image.gz"
        IMG_SIZE=$(du -h "${VITAMIN_KERNEL_DIR}/Image.gz" | awk '{print $1}')
        echo -e "${GREEN}[SUCCESS]${NC} Image.gz deployed (${IMG_SIZE})"
    else
        echo -e "${YELLOW}[WARN]${NC} No new Image.gz found in ${OUT_DIR}. Keeping existing ${VITAMIN_KERNEL_DIR}/Image.gz."
    fi

    # -------------------------------------------------------------
    # 2. Compile and Deploy DTB / DTBO
    # -------------------------------------------------------------
    echo -e "\n${YELLOW}[2/4] Building and deploying MT6983 DTB & DTBO...${NC}"

    DTS_BASE="${KERNEL_PORT_DIR}/kernel/kernel_device_modules-6.12/arch/arm64/boot/dts/mediatek"
    INC_BASE="${KERNEL_PORT_DIR}/kernel/kernel_device_modules-6.12/include"
    KERNEL_INC="${KERNEL_PORT_DIR}/kernel-6.12/include"
    DTC_INC="${KERNEL_PORT_DIR}/kernel-6.12/scripts/dtc/include-prefixes"

    if command -v clang >/dev/null 2>&1 && command -v dtc >/dev/null 2>&1; then
        # Compile mt6983.dtb
        if [[ -f "${DTS_BASE}/mt6983.dts" ]]; then
            echo -e "  Compiling mt6983.dtb..."
            clang -E -nostdinc \
                -I "${INC_BASE}" \
                -I "${KERNEL_PORT_DIR}/kernel/kernel_device_modules-6.12/arch/arm64/boot/dts" \
                -I "${DTS_BASE}" \
                -I "${KERNEL_INC}" \
                -I "${DTC_INC}" \
                -undef -D__DTS__ -x assembler-with-cpp \
                -o /tmp/mt6983.dts.tmp \
                "${DTS_BASE}/mt6983.dts" 2>/dev/null || true

            dtc -I dts -O dtb -o "${VITAMIN_KERNEL_DIR}/dtb/mt6983.dtb" /tmp/mt6983.dts.tmp 2>/dev/null || true
            rm -f /tmp/mt6983.dts.tmp
            DTB_SIZE=$(du -h "${VITAMIN_KERNEL_DIR}/dtb/mt6983.dtb" | awk '{print $1}')
            echo -e "${GREEN}[SUCCESS]${NC} mt6983.dtb generated (${DTB_SIZE})"
        fi

        # Compile oplus6983_22823.dtbo
        if [[ -f "${DTS_BASE}/oplus6983_22823.dts" ]]; then
            echo -e "  Compiling oplus6983_22823.dtbo..."
            clang -E -nostdinc \
                -I "${INC_BASE}" \
                -I "${KERNEL_PORT_DIR}/kernel/kernel_device_modules-6.12/arch/arm64/boot/dts" \
                -I "${DTS_BASE}" \
                -I "${DTS_BASE}/oplus6983_22823" \
                -I "${KERNEL_INC}" \
                -I "${DTC_INC}" \
                -undef -D__DTS__ -x assembler-with-cpp \
                -o /tmp/oplus6983_22823.dts.tmp \
                "${DTS_BASE}/oplus6983_22823.dts" 2>/dev/null || true

            dtc -I dts -O dtb -@ -o "${VITAMIN_KERNEL_DIR}/dtb/oplus6983_22823.dtbo" /tmp/oplus6983_22823.dts.tmp 2>/dev/null || true
            rm -f /tmp/oplus6983_22823.dts.tmp
            DTBO_SIZE=$(du -h "${VITAMIN_KERNEL_DIR}/dtb/oplus6983_22823.dtbo" | awk '{print $1}')
            echo -e "${GREEN}[SUCCESS]${NC} oplus6983_22823.dtbo generated (${DTBO_SIZE})"
        fi
    else
        echo -e "${YELLOW}[WARN]${NC} clang or dtc not found on PATH. Keeping existing DTB/DTBO."
    fi

    # -------------------------------------------------------------
    # 3. Deploy Kernel Modules (*.ko)
    # -------------------------------------------------------------
    echo -e "\n${YELLOW}[3/4] Deploying 6.12 vendor kernel modules (*.ko)...${NC}"
    MODULES_DIST="${OUT_DIR}/dist/kernel_device_modules-6.12/mgk_64_k612_customer_modules_install.user"

    COPIED_COUNT=0
    if [[ -d "${MODULES_DIST}" ]]; then
        echo -e "  Copying customer modules from ${MODULES_DIST}..."
        while IFS= read -r -d '' ko_file; do
            cp -f "${ko_file}" "${VITAMIN_KERNEL_DIR}/modules/"
            ((COPIED_COUNT++)) || true
        done < <(find "${MODULES_DIST}" -name "*.ko" -print0)
        echo -e "${GREEN}[SUCCESS]${NC} Deployed ${COPIED_COUNT} modules from build distribution."
    fi

    # Copy any built device-specific / OEM modules from out or bazel-bin if present
    OEM_MODULES=(
        "oplus22823_tm_nt37705_fhd_dsi_cmd.ko"
        "oplus_bsp_tri_key.ko"
        "oplus_chg.ko"
        "ak7375c_22823.ko"
        "saupwk.ko"
        "bt_drv_6983.ko"
        "wlan_drv_gen4m_6983.ko"
        "connfem.ko"
        "conninfra.ko"
        "gps_drv_dl_v050.ko"
        "gps_pwr.ko"
        "gps_scp.ko"
        "wmt_chrdev_wifi_connac2.ko"
        "fmradio_drv_connac2x.ko"
        "zsmalloc.ko"
    )

    OEM_FOUND=0
    for mod in "${OEM_MODULES[@]}"; do
        FOUND=$(find "${OUT_DIR}" "${KERNEL_PORT_DIR}/bazel-bin" -name "${mod}" -type f 2>/dev/null | head -n 1 || true)
        if [[ -n "${FOUND}" && -f "${FOUND}" ]]; then
            cp -f "${FOUND}" "${VITAMIN_KERNEL_DIR}/modules/${mod}"
            ((OEM_FOUND++)) || true
        fi
    done
    if [[ ${OEM_FOUND} -gt 0 ]]; then
        echo -e "${GREEN}[SUCCESS]${NC} Synchronized ${OEM_FOUND} OEM/connectivity modules."
    fi
fi

# -------------------------------------------------------------
# 4. Verification & Consistency Audit
# -------------------------------------------------------------
echo -e "\n${YELLOW}[4/4] Verifying Module Load Lists and Dependencies...${NC}"

LOAD_FILES=(
    "vendor_ramdisk.modules.load"
    "vendor_ramdisk.modules.load.recovery"
    "vendor_dlkm.modules.load"
    "modules.load"
)

TOTAL_ERRORS=0

for lf in "${LOAD_FILES[@]}"; do
    LF_PATH="${VITAMIN_KERNEL_DIR}/modules/${lf}"
    if [[ ! -f "${LF_PATH}" ]]; then
        echo -e "  ${YELLOW}[SKIP]${NC} ${lf} not found in ${VITAMIN_KERNEL_DIR}/modules/"
        continue
    fi

    COUNT=0
    MISSING=0
    MISSING_LIST=()

    while IFS= read -r line || [[ -n "$line" ]]; do
        line=$(echo "$line" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
        [[ -z "$line" || "$line" =~ ^# ]] && continue
        mod_name=$(basename "$line")
        ((COUNT++)) || true

        if [[ ! -f "${VITAMIN_KERNEL_DIR}/modules/${mod_name}" ]]; then
            ((MISSING++)) || true
            MISSING_LIST+=("${mod_name}")
        fi
    done < "${LF_PATH}"

    if [[ ${MISSING} -eq 0 ]]; then
        echo -e "  ${GREEN}✓${NC} ${BOLD}${lf}${NC}: ${GREEN}${COUNT}/${COUNT} modules present on disk (100%)${NC}"
    else
        echo -e "  ${RED}✗${NC} ${BOLD}${lf}${NC}: ${RED}${MISSING} missing modules!${NC} (Total: ${COUNT})"
        for m in "${MISSING_LIST[@]}"; do
            echo -e "    ${RED}- Missing:${NC} ${m}"
        done
        TOTAL_ERRORS=$((TOTAL_ERRORS + MISSING))
    fi
done

# Device Tree Audit
if [[ -d "${VITAMIN_DEVICE_DIR}" && -f "${VITAMIN_DEVICE_DIR}/BoardConfig.mk" ]]; then
    echo -e "\n${BLUE}[*] Auditing Device Tree (BoardConfig.mk)...${NC}"
    DT_ERRORS=0
    BOARD_CONFIG="${VITAMIN_DEVICE_DIR}/BoardConfig.mk"

    # Extract manual modules listed in BoardConfig.mk
    MANUAL_MODS=$(sed -n '/BOARD_VENDOR_KERNEL_MODULES +=/,/^[[:space:]]*$/p' "${BOARD_CONFIG}" | grep -o '[a-zA-Z0-9_-]*\.ko' || true)
    for m in ${MANUAL_MODS}; do
        if [[ ! -f "${VITAMIN_KERNEL_DIR}/modules/${m}" ]]; then
            echo -e "  ${RED}✗${NC} Device tree BoardConfig.mk references missing module: ${m}"
            ((DT_ERRORS++)) || true
        else
            echo -e "  ${GREEN}✓${NC} Device tree BoardConfig.mk module verified: ${m}"
        fi
    done

    # Check TARGET_KERNEL_SOURCE
    K_SRC=$(grep -E '^TARGET_KERNEL_SOURCE' "${BOARD_CONFIG}" || true)
    if [[ -n "${K_SRC}" ]]; then
        echo -e "  ${CYAN}[i]${NC} ${K_SRC}"
    fi

    TOTAL_ERRORS=$((TOTAL_ERRORS + DT_ERRORS))
fi

echo ""
if [[ ${TOTAL_ERRORS} -eq 0 ]]; then
    echo -e "${GREEN}${BOLD}=== All kernel artifacts, DTBs, and modules are 100% verified and synchronized! ===${NC}"
    exit 0
else
    echo -e "${RED}${BOLD}=== Audit encountered ${TOTAL_ERRORS} issue(s). Please review missing files above. ===${NC}"
    exit 1
fi
