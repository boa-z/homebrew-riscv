# Linux/glibc needs a case-sensitive build directory on macOS. The source
# repository is deliberately fetched without submodules so Homebrew can keep
# control of the large component downloads.
class NoRecursiveGitDownloadStrategyLinux < GitDownloadStrategy
  private

  def submodules?
    false
  end
end

class RiscvGnuToolchainLinux < Formula
  desc "RISC-V GNU toolchain targeting Linux with glibc"
  homepage "https://github.com/riscv-collab/riscv-gnu-toolchain"
  url "https://github.com/riscv/riscv-gnu-toolchain.git",
      using:    NoRecursiveGitDownloadStrategyLinux,
      revision: "cce7182f8c9e827f7219eeb59011b3fd9ac7cd2f"
  version "main"

  bottle do
    root_url "https://github.com/boa-z/homebrew-riscv/releases/download/bottles"
  end

  option "with-multilib", "Build 32-bit and 64-bit glibc multilib support"

  depends_on "bison" => :build
  depends_on "flex" => :build
  depends_on "flock" => :build
  depends_on "gawk" => :build
  depends_on "gnu-sed" => :build
  depends_on "gperf" => :build
  depends_on "make" => :build
  depends_on "patchutils" => :build
  depends_on "python" => :build
  depends_on "texinfo" => :build
  depends_on "gettext"
  depends_on "gmp"
  depends_on "isl"
  depends_on "libmpc"
  depends_on "mpfr"
  depends_on "zlib"
  depends_on "zstd"

  def install
    # Host SDK headers must not leak into the target build.
    ENV.delete "CPATH"

    # macOS ships GNU Make 3.81 as `make` and `gnumake`, while Homebrew's newer
    # GNU Make is named `gmake`. glibc rejects the system version, so expose
    # the Homebrew binary under both names it probes for during configure.
    build_tools = buildpath/"homebrew-build-tools"
    mkdir_p build_tools
    ln_s which("gmake"), build_tools/"make"
    ln_s which("gmake"), build_tools/"gnumake"
    ENV.prepend_path "PATH", build_tools
    ENV["MAKE"] = "gnumake"

    probe = buildpath/".homebrew-riscv-case-sensitive"
    begin
      rm_rf probe
      mkdir_p probe
      (probe/"lowercase").write "probe"
      if (probe/"LOWERCASE").exist?
        odie <<~EOS
          Linux/glibc builds need a case-sensitive filesystem. Set HOMEBREW_TEMP
          to a case-sensitive APFS volume and retry.
        EOS
      end
    ensure
      rm_rf probe
    end

    # The download strategy above skips all submodules. Linux/glibc needs the
    # toolchain, C library and binutils sources explicitly.
    system "git", "submodule", "update", "--depth", "1", "--init", "--recursive",
           "binutils", "gcc", "glibc"

    args = [
      "--prefix=#{prefix}",
      "--enable-linux",
      "--disable-gdb",
    ]
    args << (build.with?("multilib") ? "--enable-multilib" : "--disable-multilib")

    system "./configure", *args
    system "gmake", "linux"

    # Keep installation safe when the bare-metal formula is already linked.
    if File.exist?("#{HOMEBREW_PREFIX}/share/gdb")
      opoo "Not overwriting share/gdb"
      rm_rf "#{share}/gdb"
    end

    if File.exist?("#{HOMEBREW_PREFIX}/share/info")
      opoo "Not overwriting share/info"
      rm_rf "#{share}/info"
    end

    return unless File.exist?("#{HOMEBREW_PREFIX}/include/gdb")

    opoo "Not overwriting include/gdb"
    rm_rf "#{include}/gdb"
  end

  test do
    ENV.delete "CPATH"

    (testpath/"hello.c").write <<~C
      #include <stdio.h>

      int main(void)
      {
        puts("riscv linux");
        return 0;
      }
    C

    gcc = bin/"riscv64-unknown-linux-gnu-gcc"
    readelf = bin/"riscv64-unknown-linux-gnu-readelf"
    output = testpath/"hello"

    system gcc, "-fPIE", "-pie", testpath/"hello.c", "-o", output
    headers = shell_output("#{readelf} -h #{output}")
    assert_match(/Type:\s+DYN\b/, headers)
    assert_match "Position-Independent Executable", headers
    assert_match(/riscv64-unknown-linux-gnu/, shell_output("#{gcc} -dumpmachine"))
    assert_predicate Pathname.new(shell_output("#{gcc} -print-sysroot").strip), :directory?
  end
end
