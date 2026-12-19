"""Exercise the native Cocoa window of a frameless Qt widget, without media."""
import ctypes
from PySide6.QtCore import Qt
from PySide6.QtWidgets import QApplication, QWidget
from PySide6.QtTest import QTest

app = QApplication([])
widget = QWidget()
widget.setWindowFlag(Qt.WindowType.FramelessWindowHint)
widget.resize(540, 340)
widget.show()
widget.activateWindow()
QTest.qWait(400)
check = ctypes.CDLL("build/qt-window.dylib").checkWindow
check.argtypes = [ctypes.c_void_p]
check.restype = ctypes.c_int
assert check(int(widget.winId())) == 0
QTest.qWait(200)
print("Qt frame:", widget.geometry(), flush=True)
assert widget.size().width() == 480 and widget.size().height() == 320
widget.close()
