#!/bin/bash
set -e

# Clone the sibling repositories this Compose file and Skaffold build from

echo "Cloning BubbleMatch repositories..."

# Clone bmatch-gameserver
echo "Cloning bmatch-gameserver..."
git clone https://github.com/glad2os/bmatch-gameserver.git

# Clone bmatch-gateway
echo "Cloning bmatch-gateway..."
git clone https://github.com/glad2os/bmatch-gateway.git

# Clone bmatch-frontend
echo "Cloning bmatch-frontend..."
git clone https://github.com/glad2os/bmatch-frontend.git

# Clone bmatch-analytics (optional manual tool, not part of the default stack)
echo "Cloning bmatch-analytics..."
git clone https://github.com/glad2os/bmatch-analytics.git

echo "Cloning complete."
