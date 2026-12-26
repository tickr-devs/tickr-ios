"""Passes 127.0.0.1:8788 to the demo on 8786 and holds back only the answer to a save. Loopback only."""
import asyncio, sys
DELAY = float(sys.argv[1]); SLOW = (b"POST /settings/apply", b"POST /settings/rollback")
async def pump(r, w, client, saves):
    try:
        while data := await r.read(65536):
            if client:
                data = data.replace(b"127.0.0.1:8788", b"127.0.0.1:8786")
                if data.startswith(SLOW): saves.append(1); print("save passed on", flush=True)
            elif saves:
                saves.clear(); await asyncio.sleep(DELAY); print("answer passed on", flush=True)
            w.write(data); await w.drain()
    except (ConnectionError, OSError): pass
    finally: w.close()
async def serve(r, w):
    try: r2, w2 = await asyncio.open_connection("127.0.0.1", 8786)
    except OSError: w.close(); return
    saves = []
    await asyncio.gather(pump(r, w2, True, saves), pump(r2, w, False, saves))
async def main():
    async with await asyncio.start_server(serve, "127.0.0.1", 8788) as s: await s.serve_forever()
asyncio.run(main())
