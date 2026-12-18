# PipelinedArc

Nexys A7 hedefli, SystemVerilog ile geliştirilmiş RV32IM işlemci ve SoC
uygulamasıdır. İşlemci `IF → ID → EX → MEM → WB` biçiminde beş aşamalı,
sıralı çalışan bir pipeline kullanır.

## Temel özellikler

- IF/ID, ID/EX, EX/MEM ve MEM/WB pipeline register'ları
- EX/MEM ve MEM/WB forwarding
- Load-use bağımlılığında bubble
- Dinamik tahminci olmadan static not-taken branch yönetimi
- Alınan branch, JAL ve JALR sonrasında iki genç aşamanın flush edilmesi
- Çok çevrimli MUL/DIV işlemleri sırasında pipeline stall
- Store ve CSR işlemlerinin WB aşamasında commit edilmesi
- Precise exception ve genç instruction yan etkilerinin engellenmesi
- Hizasız load/store için `MCAUSE=4/6` ve `MTVAL` exception desteği

## Proje yapısı

```text
rtl/          İşlemci, bellek, çevre birimleri ve SoC RTL kaynakları
tb/           Birim, pipeline ve entegrasyon testbench'leri
sw/           Assembly/C yazılımı, startup, linker ve sürücüler
scripts/      Bellek dönüştürme ve UART yükleme araçları
constraints/ Nexys A7 constraint dosyaları
Makefile      Derleme ve simülasyon hedefleri
```

## Kurulum ve doğrulama

```bash
git clone --recurse-submodules https://github.com/WHOSSELEN/5-stage-pipeline.git
cd 5-stage-pipeline
make sim_rtl
```

RTL testleri için GNU Make ve Icarus Verilog (`iverilog`, `vvp`) gerekir.
Firmware ve ISA testleri için Python 3 ve RISC-V GNU araç zincirini de kurun.

| Komut | Doğrulanan kapsam |
|---|---|
| `make sim_all` | 21 RTL testi, ISA ve SoC tanılama programları, hesap makinesi |
| `make sim_riscv_tests` | 38 RV32UI ve 8 RV32UM testi |
| `make sim_benchmark sim_irq_demo` | Performans ölçümü ve zamanlayıcı kesmesi |
| `make compile_pipeline_demo compile_bootloader` | Kart demosu ve önyükleyici derlemesi |

Bu sürümde 72 simülasyon geçti. Kart için [yükleme adımlarına](KARTA_YUKLEME.txt)
ve [demo ile performans ölçümlerine](PIPELINE_DEMO_VE_BENCHMARK.md) bakın.

## Test

Cross-compiler gerektirmeyen RTL regresyonu:

```bash
make sim_rtl
```

Tekil pipeline testleri:

```bash
make sim_pipeline_forwarding
make sim_load_use
make sim_pipeline_mdu
make sim_precise_commit
make sim_cpu_exceptions
make sim_sva
```

Üretilen simülasyon dosyaları `make clean` ile temizlenir.

Firmware testleri için `riscv64-unknown-elf-gcc`, resmi ISA testleri için
`third_party/riscv-tests` alt modülü gereklidir. `rv32ui-ma_data`, donanımsal
hizasız erişim beklediğinden bu projenin exception politikasıyla uyumlu değildir.

FPGA tesliminden önce Vivado sentezi, 100 MHz timing sonucu ve kart üzerindeki
çalışma ayrıca doğrulanmalıdır.
