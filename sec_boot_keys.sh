#!/bin/bash

# --- Configuration ---
KEY_DIR="/root/mok-keys"
MOK_KEY="$KEY_DIR/MOK.key"
MOK_DER="$KEY_DIR/MOK.der"
MOK_PEM="$KEY_DIR/MOK.pem"
HOOK_FILE="/etc/kernel/postinst.d/zz-sign-kernel"

# 1. Install necessary tools
echo "Step 1: Installing sbsigntool and mokutil..."
sudo apt update && sudo apt install -y sbsigntool mokutil openssl

# 2. Create the Key Directory
sudo mkdir -p "$KEY_DIR"

# 3. Generate Keys (Only if they don't exist)
if [ ! -f "$MOK_KEY" ]; then
    echo "Step 2: Generating new MOK keys..."
    sudo openssl req -new -x509 -newkey rsa:2048 -keyout "$MOK_KEY" -outform DER -out "$MOK_DER" -nodes -days 36500 -subj "/CN=Ubuntu Custom Kernel/"
    # Create PEM version for sbsign
    sudo openssl x509 -in "$MOK_DER" -inform DER -out "$MOK_PEM" -outform PEM
else
    echo "Step 2: Keys already exist in $KEY_DIR. Skipping generation."
fi

# 4. Sign the Current Kernel
KVER=$(uname -r)
echo "Step 3: Signing currently active kernel ($KVER)..."
sudo sbsign --key "$MOK_KEY" --cert "$MOK_PEM" /boot/vmlinuz-"$KVER" --output /boot/vmlinuz-"$KVER".signed
sudo mv /boot/vmlinuz-"$KVER".signed /boot/vmlinuz-"$KVER"

# 5. Create the Automation Hook for future updates
echo "Step 4: Setting up automation for future kernel updates..."
sudo bash -c "cat <<EOF > $HOOK_FILE
#!/bin/bash
# Automatically signs new kernels on update
KVER=\$1
# Check if key exists before signing
if [ -f $MOK_KEY ]; then
    sbsign --key $MOK_KEY --cert $MOK_PEM /boot/vmlinuz-\$KVER --output /boot/vmlinuz-\$KVER.signed
    mv /boot/vmlinuz-\$KVER.signed /boot/vmlinuz-\$KVER
    echo 'Kernel \$KVER has been successfully signed by MOK script.'
fi
EOF"

sudo chmod +x "$HOOK_FILE"
sudo update-grub

# 6. CRITICAL: Import the key to UEFI (MOK Enrollment)
echo ""
echo "--------------------------------------------------------"
echo "STEP 5: IMPORTING KEY TO UEFI"
echo "--------------------------------------------------------"
echo "You will now be asked to create a temporary password."
echo "You MUST remember this password for the next reboot!"
echo "--------------------------------------------------------"
sudo mokutil --import "$MOK_DER"

echo ""
echo "Setup complete! Please REBOOT your computer now."
echo "During boot, you will see a blue screen (MOK Management)."
echo "Select: Enroll MOK -> Continue -> Yes -> [Enter your password] -> Reboot."
