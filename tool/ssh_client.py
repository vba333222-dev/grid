#!/usr/bin/env python3
"""
SSH Remote Client for Grid Project Management
Handles SSH connections with password authentication and command execution.
"""

import sys
import subprocess
import os

def ssh_connect(host, username, password, commands=None):
    """
    Connect to SSH server and execute commands.
    """
    ssh_command = [
        'ssh',
        '-o', 'StrictHostKeyChecking=no',
        '-o', 'UserKnownHostsFile=/dev/null',
        '-o', 'BatchMode=no',
        f'{username}@{host}'
    ]
    
    if commands:
        # Execute single command
        full_command = ' && '.join(commands)
        ssh_command.extend(['bash', '-c', f"'{full_command}'"])
    
    try:
        # Use SSH_ASKPASS for password handling
        env = os.environ.copy()
        env['SSH_ASKPASS'] = '/tmp/ssh_pass.sh'
        env['SSH_ASKPASS_REQUIRE'] = 'force'
        env['DISPLAY'] = ':0'
        
        # Create password script
        with open('/tmp/ssh_pass.sh', 'w') as f:
            f.write(f'#!/bin/bash\necho "{password}"\n')
        os.chmod('/tmp/ssh_pass.sh', 0o700)
        
        result = subprocess.run(
            ssh_command,
            env=env,
            capture_output=True,
            text=True,
            timeout=30
        )
        
        print(result.stdout)
        if result.stderr:
            print("STDERR:", result.stderr)
        
        return result.returncode == 0
        
    except subprocess.TimeoutExpired:
        print("Connection timeout")
        return False
    except Exception as e:
        print(f"Error: {e}")
        return False
    finally:
        # Cleanup
        if os.path.exists('/tmp/ssh_pass.sh'):
            os.remove('/tmp/ssh_pass.sh')

if __name__ == '__main__':
    if len(sys.argv) < 3:
        print("Usage: python ssh_client.py <host> <username> [password] [command1] [command2] ...")
        print("Example: python ssh_client.py 100.125.54.116 dec_prx01 mypass 'systemctl status nginx'")
        sys.exit(1)
    
    host = sys.argv[1]
    username = sys.argv[2]
    password = sys.argv[3] if len(sys.argv) > 3 else input("Password: ")
    commands = sys.argv[4:] if len(sys.argv) > 4 else None
    
    ssh_connect(host, username, password, commands)
