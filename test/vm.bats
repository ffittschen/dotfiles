setup() { load helper; }

@test "the VM preparation refuses to run on a real Mac" {
  [ "$(sysctl -n kern.hv_vmm_present)" = 0 ] || skip "this is a VM"
  run /bin/bash "$REPO/test/vm/prepare-guest.sh"
  assert_fails
  assert_has "only runs inside a virtual machine"
}

@test "the rehearsal needs to know the kind of Mac" {
  run /bin/bash "$REPO/test/vm/rehearse.sh"
  assert_fails
  assert_has "work|personal"
}
