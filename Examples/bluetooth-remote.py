"""The other side of bluetooth-remote.lua, for a Raspberry Pi or a computer.

Install Bleak first: pip install bleak
Run the script on the iPhone, and then: python3 bluetooth-remote.py
"""
import asyncio
import struct

from bleak import BleakClient, BleakScanner

UART = "6e400001-b5a3-f393-e0a9-e50e24dcca9e"
TO_PHONE = "6e400002-b5a3-f393-e0a9-e50e24dcca9e"
FROM_PHONE = "6e400003-b5a3-f393-e0a9-e50e24dcca9e"
TILT = "0000ffe1-0000-1000-8000-00805f9b34fb"


def on_command(_, data):
    # Drive a robot or switch a light here.
    print("command:", data.decode().strip())


def on_tilt(_, data):
    pitch, roll = struct.unpack("<hh", data)
    print(f"pitch {pitch}, roll {roll}")


async def main():
    print("Looking for the iPhone...")
    # By its service: some systems show the iPhone's own name.
    phone = await BleakScanner.find_device_by_filter(
        lambda device, seen: UART in seen.service_uuids, timeout=30)
    if phone is None:
        raise SystemExit("Not found. Is the script running, with the app on screen?")
    gone = asyncio.Event()
    async with BleakClient(phone, disconnected_callback=lambda _: gone.set()) as client:
        await client.start_notify(FROM_PHONE, on_command)
        await client.start_notify(TILT, on_tilt)
        await client.write_gatt_char(TO_PHONE, b"Hello from the computer", response=True)
        print("Connected. Press Ctrl+C to stop.")
        await gone.wait()
    print("The iPhone is gone.")


if __name__ == "__main__":
    asyncio.run(main())
