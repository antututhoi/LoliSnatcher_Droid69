"""Makes the fake cloud slow: a wait before every request, and a speed limit."""
import asyncio, sys
SRC, DST, WAIT, KBS = int(sys.argv[1]), int(sys.argv[2]), float(sys.argv[3]), int(sys.argv[4])
async def pipe(r, w, wait):
    loop = asyncio.get_running_loop(); last = 0
    try:
        while (b := await r.read(32768)):
            if wait and loop.time() - last > 0.05: await asyncio.sleep(wait)
            w.write(b); await w.drain(); await asyncio.sleep(len(b) / 1024 / KBS); last = loop.time()
    except Exception: pass
    finally:
        try: w.close()
        except Exception: pass
async def conn(r, w):
    try: r2, w2 = await asyncio.open_connection('127.0.0.1', DST)
    except Exception: w.close(); return
    await asyncio.gather(pipe(r, w2, WAIT), pipe(r2, w, 0))
async def main():
    s = await asyncio.start_server(conn, '0.0.0.0', SRC)
    async with s: await s.serve_forever()
asyncio.run(main())
