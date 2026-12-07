#!/usr/bin/env python3
"""burstproxy.py LISTEN_PORT SERVER_PORT MS -- a TCP proxy that holds what the
server sends and lets it through every MS milliseconds, the way a stream over
the internet arrives: in bursts, so a client's READ comes back full and its
decoder is busy for many frames in a row. What the client sends goes at once.
MS "t" (trickle): random pieces of 1-40 bytes, 0-15 ms apart, so frames split
anywhere across the client's READs. (FujiBlast's, with the trickle.)"""
import asyncio
import random
import sys


async def up(r, w):
    try:
        while data := await r.read(4096):
            w.write(data)
            await w.drain()
    except (ConnectionError, asyncio.CancelledError):
        pass
    finally:
        w.close()


async def down(r, w, period):
    buf = bytearray()
    done = False

    async def reader():
        nonlocal done
        try:
            while data := await r.read(4096):
                buf.extend(data)
        except (ConnectionError, asyncio.CancelledError):
            pass
        done = True

    task = asyncio.ensure_future(reader())
    try:
        while not (done and not buf):
            if period is None:                      # trickle
                await asyncio.sleep(random.random() * 0.015)
                n = random.randint(1, 40)
            else:
                await asyncio.sleep(period)
                n = len(buf)
            if buf:
                w.write(bytes(buf[:n]))
                del buf[:n]
                await w.drain()
    except (ConnectionError, asyncio.CancelledError):
        pass
    finally:
        task.cancel()
        w.close()


async def handle(cr, cw):
    sr, sw = await asyncio.open_connection("127.0.0.1", int(sys.argv[2]))
    period = None if sys.argv[3].startswith("t") else int(sys.argv[3]) / 1000
    await asyncio.gather(up(cr, sw), down(sr, cw, period))


async def main():
    srv = await asyncio.start_server(handle, "127.0.0.1", int(sys.argv[1]))
    async with srv:
        await srv.serve_forever()


asyncio.run(main())
