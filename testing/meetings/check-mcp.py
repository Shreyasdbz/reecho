"""Exercise Reecho's debug executable with the official MCP client and an isolated, synthetic library."""
import asyncio
import json
import subprocess
import sys
import tempfile
from pathlib import Path

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client


async def check(executable, root, client, token, authorized):
    server = StdioServerParameters(command=executable, args=["--meetings-mcp"], env={
        "REECHO_DEBUG_MCP_ROOT": str(root), "REECHO_MCP_CLIENT": client, "REECHO_MCP_TOKEN": token,
    })
    async with stdio_client(server) as (reader, writer), ClientSession(reader, writer) as session:
        await session.initialize()
        assert {t.name for t in (await session.list_tools()).tools} == {"search_meetings", "get_meeting_transcript"}
        result = await session.call_tool("search_meetings", {})
        if not authorized:
            assert result.isError
            return
        rows = json.loads(result.content[0].text)["meetings"]
        assert len(rows) == 1 and rows[0]["title"] == "Fixture 0"
        args = {"id": rows[0]["id"]}
        text = ""
        while True:
            result = await session.call_tool("get_meeting_transcript", args)
            assert not result.isError
            payload = json.loads(result.content[0].text)
            if "offset" not in args:
                assert payload["speakers"] == [{"number": 1, "name": "Ari"}]
            text += payload["text"]
            if "nextOffset" not in payload:
                break
            args["offset"] = payload["nextOffset"]
        assert text == "Ari (estimate): Meeting text.\nSpeaker 2 (estimate): " + "Meeting text. " * 999
        for suffix in (2, 3):
            other = f"00000000-0000-4000-8000-{suffix:012}"
            assert (await session.call_tool("get_meeting_transcript", {"id": other})).isError
        (root / "Assistant Access" / (client + ".json")).unlink()
        assert (await session.call_tool("get_meeting_transcript", args)).isError


async def main():
    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        subprocess.run(["swift", str(Path(__file__).with_name("mcp-fixture.swift")), directory], check=True)
        await check(sys.argv[1], root, "Claude Desktop", "test-only-ChatGPT Desktop", False)
        for client in ("Claude Desktop", "ChatGPT Desktop"):
            await check(sys.argv[1], root, client, "test-only-" + client, True)
    print("Passed MCP negotiation, per-client grants, scoped listing, paged fetch and live revocation.")


if __name__ == "__main__":
    asyncio.run(main())
