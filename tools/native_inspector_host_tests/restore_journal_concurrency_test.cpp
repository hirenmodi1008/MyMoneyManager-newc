#include <cassert>
#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <sys/file.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <fcntl.h>
#include <unistd.h>

// Linux host integration test for the same flock/O_APPEND/fsync primitives
// used by the platform journal adapters. This does not execute Android/iOS code.
static int append_if_snapshot_matches(const char* path, const std::string& expected,
                                      const std::string& next) {
  const int fd = open(path, O_RDWR | O_APPEND | O_CLOEXEC);
  if (fd < 0) return 20;
  if (flock(fd, LOCK_EX) != 0) { close(fd); return 21; }

  if (lseek(fd, 0, SEEK_SET) < 0) { flock(fd, LOCK_UN); close(fd); return 22; }
  std::string contents;
  char buffer[128];
  for (;;) {
    const ssize_t count = read(fd, buffer, sizeof(buffer));
    if (count < 0 && errno == EINTR) continue;
    if (count < 0) { flock(fd, LOCK_UN); close(fd); return 23; }
    if (count == 0) break;
    contents.append(buffer, static_cast<size_t>(count));
  }

  if (!contents.empty() && contents.back() == '\n') contents.pop_back();
  const size_t newline = contents.rfind('\n');
  const std::string last = newline == std::string::npos
      ? contents : contents.substr(newline + 1);
  if (last != expected) { flock(fd, LOCK_UN); close(fd); return 10; }

  size_t offset = 0;
  while (offset < next.size()) {
    const ssize_t count = write(fd, next.data() + offset, next.size() - offset);
    if (count < 0 && errno == EINTR) continue;
    if (count <= 0) { flock(fd, LOCK_UN); close(fd); return 24; }
    offset += static_cast<size_t>(count);
  }
  if (fsync(fd) != 0) { flock(fd, LOCK_UN); close(fd); return 25; }
  flock(fd, LOCK_UN);
  close(fd);
  return 0;
}

int main() {
  char path[] = "/tmp/mmm_journal_lock_XXXXXX";
  const int initial = mkstemp(path);
  assert(initial >= 0);
  const char seed[] = "seed\n";
  assert(write(initial, seed, sizeof(seed) - 1) == static_cast<ssize_t>(sizeof(seed) - 1));
  assert(fsync(initial) == 0);
  close(initial);

  int gate[2];
  assert(pipe(gate) == 0);
  pid_t children[2];
  const std::string records[2] = {"writer_a\n", "writer_b\n"};
  for (int i = 0; i < 2; ++i) {
    children[i] = fork();
    assert(children[i] >= 0);
    if (children[i] == 0) {
      close(gate[1]);
      char token = 0;
      if (read(gate[0], &token, 1) != 1) _exit(30);
      close(gate[0]);
      _exit(append_if_snapshot_matches(path, "seed", records[i]));
    }
  }
  close(gate[0]);
  const char release[2] = {'x', 'x'};
  assert(write(gate[1], release, sizeof(release)) == 2);
  close(gate[1]);

  int success = 0;
  int stale = 0;
  for (pid_t child : children) {
    int status = 0;
    assert(waitpid(child, &status, 0) == child);
    assert(WIFEXITED(status));
    const int code = WEXITSTATUS(status);
    if (code == 0) ++success;
    else if (code == 10) ++stale;
    else {
      std::fprintf(stderr, "unexpected child exit: %d\n", code);
      std::abort();
    }
  }
  assert(success == 1 && stale == 1);

  const int verify = open(path, O_RDONLY | O_CLOEXEC);
  assert(verify >= 0);
  std::string final_contents;
  char final_buffer[128];
  for (;;) {
    const ssize_t count = read(verify, final_buffer, sizeof(final_buffer));
    assert(count >= 0);
    if (count == 0) break;
    final_contents.append(final_buffer, static_cast<size_t>(count));
  }
  close(verify);
  assert(final_contents == "seed\nwriter_a\n" ||
         final_contents == "seed\nwriter_b\n");
  assert(unlink(path) == 0);
  std::puts("PASS: concurrent processes serialize journal append and reject stale snapshot");
  return 0;
}
