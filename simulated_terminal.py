import subprocess
import shlex
from datetime import datetime
from typing import Dict, Optional


class SimulatedTerminal:
    """
    Executes REAL system commands.
    Works on Linux, macOS, WSL, and most BSDs.
    """

    def __init__(self):
        self.command_history = []

    def execute(self, command: str) -> str:
        """Execute a real system command and return its output."""
        command = command.strip()
        if not command:
            return ""

        # Save command in history
        self.command_history.append({
            "command": command,
            "timestamp": datetime.now().isoformat()
        })

        # Handle built-in pseudo commands (optional)
        if command == "history":
            return self._cmd_history()

        if command == "exit":
            return "exit"

        return self._run_system_command(command)

    # ----------------------------------------------------------------------

    def _run_system_command(self, command: str) -> str:
        """Actually run the command using subprocess."""
        try:
            # Prefer shell=False when possible for safety,
            # but shell=True allows pipes, redirects, &&, ||
            result = subprocess.run(
                command,
                shell=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True
            )
            output = result.stdout + result.stderr
            return output if output else "(no output)\n"

        except Exception as e:
            return f"Error executing command: {e}"

    # ----------------------------------------------------------------------

    def _cmd_history(self) -> str:
        """Return the command history."""
        if not self.command_history:
            return "No history."

        out = []
        for i, item in enumerate(self.command_history, 1):
            out.append(f"{i}  {item['command']}")

        return "\n".join(out)
