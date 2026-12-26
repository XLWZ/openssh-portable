#	Placed in the Public Domain.

tid="putty ed448"

puttysetup

# Skip if Ed448 is not compiled in
case "$SSH_KEYTYPES" in
*ssh-ed448*)	;;
*)		skip "Ed448 not supported" ;;
esac

# Skip if PuTTY doesn't support Ed448 (requires >= 0.81)
if ! "$PUTTYGEN" -t ed448 -o ${OBJ}/putty.ed448 \
    --random-device=/dev/urandom \
    --new-passphrase /dev/null < /dev/null > /dev/null 2>&1; then
	skip "PuTTY does not support Ed448"
fi

# Add PuTTY Ed448 key to authorized_keys
"$PUTTYGEN" -O public-openssh ${OBJ}/putty.ed448 \
    >> $OBJ/authorized_keys_$USER

# Basic data transfer with PuTTY Ed448 user key
verbose "$tid: transfer data"
rm -f ${COPY}
env HOME=$PWD ${PLINK} -load localhost_proxy -batch \
    -i ${OBJ}/putty.ed448 cat ${DATA} > ${COPY}
if [ $? -ne 0 ]; then
	fail "ssh cat $DATA failed"
fi
cmp ${DATA} ${COPY}		|| fail "corrupted copy"

# OpenSSH-generated Ed448 key -> puttygen conversion -> plink auth
verbose "$tid: openssh ed448 key imported by puttygen"
rm -f ${OBJ}/openssh_ed448_putty ${OBJ}/openssh_ed448_putty.pub \
    ${OBJ}/openssh_ed448.ppk ${OBJ}/openssh_ed448_fromppk.pub \
    ${OBJ}/openssh_ed448_orig.pub ${OBJ}/openssh_ed448_ppk.pub
${SSHKEYGEN} -q -N '' -t ed448 \
    -f ${OBJ}/openssh_ed448_putty || \
    fail "ssh-keygen of Ed448 key for PuTTY failed"
"$PUTTYGEN" ${OBJ}/openssh_ed448_putty -O private \
    -o ${OBJ}/openssh_ed448.ppk \
    --old-passphrase /dev/null --new-passphrase /dev/null \
    < /dev/null > /dev/null 2>&1 || \
    fail "puttygen failed to import OpenSSH Ed448 key"
"$PUTTYGEN" -O public-openssh ${OBJ}/openssh_ed448.ppk \
    > ${OBJ}/openssh_ed448_fromppk.pub || \
    fail "puttygen failed to export imported Ed448 public key"
awk '{print $1 " " $2}' ${OBJ}/openssh_ed448_putty.pub \
    > ${OBJ}/openssh_ed448_orig.pub
awk '{print $1 " " $2}' ${OBJ}/openssh_ed448_fromppk.pub \
    > ${OBJ}/openssh_ed448_ppk.pub
if ! cmp ${OBJ}/openssh_ed448_orig.pub \
    ${OBJ}/openssh_ed448_ppk.pub > /dev/null 2>&1; then
	fail "puttygen imported a different Ed448 key"
fi
cat ${OBJ}/openssh_ed448_fromppk.pub >> $OBJ/authorized_keys_$USER
rm -f ${COPY}
env HOME=$PWD ${PLINK} -load localhost_proxy -batch \
    -i ${OBJ}/openssh_ed448.ppk cat ${DATA} > ${COPY}
if [ $? -ne 0 ]; then
	fail "plink auth with OpenSSH-generated Ed448 key failed"
fi
cmp ${DATA} ${COPY}		|| \
    fail "corrupted copy with OpenSSH-generated Ed448 key"

# Ed448 host key: PuTTY client connects to sshd offering Ed448 host key
verbose "$tid: ed448 host key"
grep -vi hostkey ${OBJ}/sshd_proxy > ${OBJ}/sshd_proxy_ed448
echo "HostKey ${OBJ}/ssh-ed448" >> ${OBJ}/sshd_proxy_ed448

# Get SHA256 fingerprint for PuTTY's -hostkey option
ed448fp=`${SSHKEYGEN} -l -E sha256 -f ${OBJ}/ssh-ed448.pub | awk '{print $2}'`

# Create a PuTTY session that proxies through ed448-only sshd
rm -f ${OBJ}/.putty/sessions/ed448_host
echo "Protocol=ssh" >> ${OBJ}/.putty/sessions/ed448_host
echo "HostName=127.0.0.1" >> ${OBJ}/.putty/sessions/ed448_host
echo "PortNumber=$PORT" >> ${OBJ}/.putty/sessions/ed448_host
echo "ProxyMethod=5" >> ${OBJ}/.putty/sessions/ed448_host
echo "ProxyTelnetCommand=${OBJ}/sshd-log-wrapper.sh -i -f ${OBJ}/sshd_proxy_ed448" \
    >> ${OBJ}/.putty/sessions/ed448_host
echo "ProxyLocalhost=1" >> ${OBJ}/.putty/sessions/ed448_host

rm -f ${COPY}
env HOME=$PWD ${PLINK} -load ed448_host -batch \
    -hostkey ${ed448fp} \
    -i ${OBJ}/putty.rsa2 \
    cat ${DATA} > ${COPY}
if [ $? -ne 0 ]; then
	fail "ssh cat with ed448 host key failed"
fi
cmp ${DATA} ${COPY}		|| fail "corrupted copy with ed448 host key"

rm -f ${OBJ}/putty.ed448 ${OBJ}/sshd_proxy_ed448 ${COPY} \
    ${OBJ}/openssh_ed448_putty ${OBJ}/openssh_ed448_putty.pub \
    ${OBJ}/openssh_ed448.ppk ${OBJ}/openssh_ed448_fromppk.pub \
    ${OBJ}/openssh_ed448_orig.pub ${OBJ}/openssh_ed448_ppk.pub
