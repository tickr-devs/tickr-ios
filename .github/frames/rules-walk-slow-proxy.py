"""Passes 127.0.0.1:8788 to the demo on 8786 and delays only the save of a setting. Loopback only."""
import asyncio, sys
DELAY = float(sys.argv[1]); SLOW = (b"POST /settings/apply", b"POST /settings/rollback")
async def pump(r, w, client):
    try:
        while data := await r.read(65536):
            if client:
                data = data.replace(b"127.0.0.1:8788", b"127.0.0.1:8786")
                if data.startswith(SLOW):
                    print("save held", flush=True); await asyncio.sleep(DELAY); print("save passed on", flush=True)
            w.write(data); await w.drain()
    except (ConnectionError, OSError): pass
    finally: w.close()
async def serve(r, w):
    try: r2, w2 = await asyncio.open_connection("127.0.0.1", 8786)
    except OSError: w.close(); return
    await asyncio.gather(pump(r, w2, True), pump(r2, w, False))
async def main():
    async with await asyncio.start_server(serve, "127.0.0.1", 8788) as s: await s.serve_forever()
asyncio.run(main())
