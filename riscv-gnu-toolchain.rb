# Avoids pulling in all submodules because so big, especially w/ recursive
class NoRecursiveGitDownloadStrategy < GitDownloadStrategy
  private

  def submodules?
    false
  end
end

class RiscvGnuToolchain < Formula
  desc "RISC-V Compiler GNU Toolchain using newlib"
  homepage "http://riscv.org"
  url "https://github.com/riscv/riscv-gnu-toolchain.git", :using => NoRecursiveGitDownloadStrategy
  version "main"

  bottle do
    root_url "https://github.com/boa-z/homebrew-riscv/releases/download/bottles"
    sha256 arm64_golden_gate: "c562e4b4e0650d7bc39ba6f72ccfe84a8d6a02542e805c10ba1f71f3da09a6a5"
  end

  # Standard multilibs plus rv32imafdc/ilp32d (RV32 double-precision ABI).
  MULTILIB_GENERATOR = [
    "rv32i-ilp32--c",
    "rv32im-ilp32--c",
    "rv32iac-ilp32--",
    "rv32imac-ilp32--",
    "rv32imafc-ilp32f-rv32imafdc-",
    "rv64imac-lp64--",
    "rv64imafdc-lp64d--",
    "rv32imafdc-ilp32d--",
  ].freeze

  # enabling multilib by default, must choose to build without
  option "with-NOmultilib", "Build WITHOUT multilib support"

  depends_on "gawk" => :build
  depends_on "gnu-sed" => :build
  depends_on "make" => :build
  depends_on "flock" => :build
  depends_on "texinfo" => :build
  depends_on "gettext"
  depends_on "gmp"
  depends_on "isl"
  depends_on "libmpc"
  depends_on "mpfr"
  depends_on "zstd"

  def install
    # disable crazy flag additions
    ENV.delete "CPATH"

    # need to pull in needed submodules (now that they are disabled above)
    system "git", "submodule", "update", "--depth", "1", "--init", "--recursive", "newlib"
    system "git", "submodule", "update", "--depth", "1", "--init", "--recursive", "gcc"

    args = [
      "--prefix=#{prefix}",
      "--with-cmodel=medany",
      "--disable-gdb"
    ]
    unless build.with?("NOmultilib")
      args << "--enable-multilib"
      args << "--with-multilib-generator=#{MULTILIB_GENERATOR.join(";")}"
    end

    system "./configure", *args
    system "gmake"

    # don't install gdb bindings if system already has them
    if File.exist?("#{HOMEBREW_PREFIX}/share/gdb")
      opoo "Not overwriting share/gdb"
      rm_rf "#{share}/gdb"
    end
    
    # don't install info if system already has them
    if File.exist?("#{HOMEBREW_PREFIX}/share/info")
      opoo "Not overwriting share/info"
      rm_rf "#{share}/info"
    end

    # don't install gdb includes if system already has them
    if File.exist?("#{HOMEBREW_PREFIX}/include/gdb")
      opoo "Not overwriting include/gdb"
      rm_rf "#{include}/gdb"
    end
  end

  test do
    # Avoid host SDK headers leaking into the cross compiler via Homebrew's test environment.
    ENV.delete "CPATH"

    (testpath/"hello.c").write <<~C
      #include <stdio.h>

      int main(void)
      {
        double value = 1.5;
        printf("%.1f\\n", value + 2.5);
        return 0;
      }
    C

    gcc = bin/"riscv64-unknown-elf-gcc"
    readelf = bin/"riscv64-unknown-elf-readelf"

    multilibs = [
      ["rv32i", "ilp32"],
      ["rv32im", "ilp32"],
      ["rv32iac", "ilp32"],
      ["rv32imac", "ilp32"],
      ["rv32imafc", "ilp32f"],
      ["rv32imafdc", "ilp32d"],
      ["rv64imac", "lp64"],
      ["rv64imafdc", "lp64d"],
    ]

    if build.with?("NOmultilib")
      system gcc, testpath/"hello.c", "-o", testpath/"hello"
    else
      assert_match %r{rv32imafdc\S*/ilp32d}, shell_output("#{gcc} -print-multi-lib")

      multilibs.each do |arch, abi|
        dir = shell_output("#{gcc} -march=#{arch} -mabi=#{abi} -print-multi-directory").strip
        assert_match %r{\A#{arch}\S*/#{abi}\z}, dir
        output = testpath/"hello-#{arch}-#{abi}"
        system gcc, "-march=#{arch}", "-mabi=#{abi}", testpath/"hello.c", "-o", output
        headers = shell_output("#{readelf} -h #{output}")
        assert_match(/ELF(32|64)/, headers)
        assert_match "double-float ABI", headers if arch == "rv32imafdc"
      end

      # Standard GCC arch aliases must keep resolving to a compatible multilib.
      system gcc, "-march=rv32gc", "-mabi=ilp32f", testpath/"hello.c", "-o", testpath/"hello-rv32gc"
      system gcc, "-march=rv32gc", "-mabi=ilp32d", testpath/"hello.c", "-o", testpath/"hello-rv32gc-d"
      system gcc, "-march=rv64gc", "-mabi=lp64d", testpath/"hello.c", "-o", testpath/"hello-rv64gc"
    end
  end
end
