#!/usr/bin/env python3
"""Read-only local hardware & build-baseline probe for Phase 3 Roofline modeling."""
import ctypes
import hashlib
import os
import platform
import subprocess
import sys


def run_cmd(args):
    try:
        out = subprocess.check_output(args, stderr=subprocess.STDOUT, text=True, timeout=15)
        return out.strip()
    except Exception as e:
        return f"UNAVAILABLE ({e})"


def main():
    qpc_freq = ctypes.c_int64(0)
    ctypes.windll.kernel32.QueryPerformanceFrequency(ctypes.byref(qpc_freq))

    cpu_info = run_cmd([
        "powershell", "-NoProfile", "-Command",
        "Get-CimInstance Win32_Processor | Select-Object Name,NumberOfCores,NumberOfLogicalProcessors,MaxClockSpeed,L2CacheSize,L3CacheSize | ConvertTo-Json -Compress"
    ])
    mem_info = run_cmd([
        "powershell", "-NoProfile", "-Command",
        "Get-CimInstance Win32_PhysicalMemory | Select-Object Capacity,Speed | ConvertTo-Json -Compress"
    ])
    gpu_info = run_cmd([
        "powershell", "-NoProfile", "-Command",
        "Get-CimInstance Win32_VideoController | Select-Object Name,DriverVersion,AdapterRAM,CurrentRefreshRate,CurrentHorizontalResolution,CurrentVerticalResolution | ConvertTo-Json -Compress"
    ])

    print("=== LOCAL HARDWARE PROBE ===")
    print(f"OS: {platform.platform()}")
    print(f"QPC_Frequency_Hz: {qpc_freq.value}")
    print(f"CPU: {cpu_info}")
    print(f"RAM: {mem_info}")
    print(f"GPU: {gpu_info}")


if __name__ == "__main__":
    main()
