"""Exercise the macOS placement code with native Qt windows, without media."""
import ctypes
from PySide6.QtCore import Qt
from PySide6.QtWidgets import QApplication, QWidget, QDialog
from PySide6.QtTest import QTest

app = QApplication([])
check = ctypes.CDLL("build/qt-window.dylib").checkWindow
check.argtypes = [ctypes.c_int]
check.restype = ctypes.c_int

for kind in range(3):
    widget = QDialog() if kind == 1 else QWidget()
    if kind != 2:
        widget.setWindowFlag(Qt.WindowType.FramelessWindowHint)
    if kind == 1:
        widget.setModal(True)
    widget.resize(540, 340)
    widget.show()
    widget.activateWindow()
    QTest.qWait(400)
    status = check(kind)
    assert status == 0, f"window kind {kind} failed at check {status}"
    widget.close()
    QTest.qWait(100)
print("Qt checks passed: frameless placement, modal exclusion, standard window")
