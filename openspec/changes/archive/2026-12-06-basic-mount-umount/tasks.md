# Tasks

## 1. VC83 BASIC Extension (`vc83_serial`)

- [x] 1.1 Define `DEVCTL_MOUNT` (`$03`), `DEVCTL_UMOUNT` (`$04`), `TOK_MOUNT` (`$7E`), and `TOK_UMOUNT` (`$7F`) and add `MOUNT`/`UMOUNT` entries to `extension_statement_keywords`, `extension_statement_vectors_l`, `extension_statement_vectors_h`, `extension_statement_flags` (`PROLOG_POP_STRING`), and `extension_pvm_statements` (`BRANCH_IF_RANGE TOK_MOUNT, 2, pvm_expression`) in `targets/vc83_serial/vc83_serial.inc`; implement `exec_mount` and `exec_umount` forwarding to `API_DEVCTL` (`$E003`) in `targets/vc83_serial/vc83_serial_extension.s`. Verify `make` builds all targets cleanly (passing all `.assert` checks and keeping `apple2` within 8K) and `make test && make expect_test` pass with zero failures.

## 2. End-to-End Verification & Parent-Repo Integration

- [x] 2.1 Rebuild the VC83 OS flash image (`make -C submodules/vc83os` from the `vc83computer` workspace) so `B:BOOT.PRG` packages the updated `basic_vc83_serial` binary, add an end-to-end simulator test in `vc83computer` verifying `MOUNT` (literal and expression), `UMOUNT`, `LIST`, syntax/type errors, and OS `ERR_IO_ERROR` propagation, and verify the simulator test passes.
- [x] 2.2 Update VC83 BASIC documentation in `vc83computer` (`.agents/skills/basic/SKILL.md` and `doc/vc83_filesystem.md`) to list `MOUNT` and `UMOUNT` and verify the documented syntax matches the `vc83-storage-commands` spec.
