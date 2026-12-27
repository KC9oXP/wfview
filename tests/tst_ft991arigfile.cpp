#include "yaesuvalues.h"

#include <QSettings>
#include <QtTest>

// The FT-991A differs from the FT-710 in ways that are only described in its rig file.
class Ft991aRigFileTest : public QObject
{
    Q_OBJECT

private slots:
    void identity();
    void commands();
    void widthsFollowTheNarrowSetting();
};

namespace
{
const QString rigFile = QStringLiteral(WFVIEW_RIGS_DIR "/FT-991A.rig");
}

void Ft991aRigFileTest::identity()
{
    QSettings rig(rigFile, QSettings::IniFormat);
    rig.beginGroup("Rig");
    QCOMPARE(rig.value("Manufacturer").toInt(), 2);
    QCOMPARE(rig.value("Model").toString(), QStringLiteral("FT-991A"));
    QCOMPARE(rig.value("CIVAddress").toInt(), 670); // ID0670;
    QCOMPARE(rig.value("HasSpectrum").toBool(), false);
    QCOMPARE(rig.value("ToneSquelchIsOne").toBool(), true); // CT01 is tone squelch
    QCOMPARE(rig.value("SplitSetBase").toInt(), 2);         // FT2 off, FT3 on
    QCOMPARE(rig.value("TunerTuneValue").toInt(), 2);       // AC002
    QCOMPARE(rig.value("MemoryReplyLacksChannel").toBool(), true);
}

void Ft991aRigFileTest::commands()
{
    QSettings rig(rigFile, QSettings::IniFormat);
    QHash<QString, QString> strings;
    const int count = rig.beginReadArray("Rig/Commands");
    for (int i = 0; i < count; ++i)
    {
        rig.setArrayIndex(i);
        const QString type = rig.value("Type").toString();
        const QString string = rig.value("String").toString();
        QVERIFY2(!type.isEmpty() && !strings.contains(type), qPrintable(type));
        strings.insert(type, string);
        // The FT-991A has no scope data, second mode register, ST, CF or VS.
        QVERIFY2(!string.startsWith("SS") && !string.startsWith("CF") && !string.startsWith("VS"), qPrintable(string));
        QVERIFY2(string != "MD1" && string != "ST", qPrintable(string));
    }
    rig.endArray();
    QCOMPARE(strings.value("Split/Duplex"), QStringLiteral("FT"));
    QCOMPARE(strings.value("RIT Status"), QStringLiteral("RT"));
    // MT carries the whole channel and its name, so there is no separate tag command.
    QCOMPARE(strings.value("Memory Contents"), QStringLiteral("MT"));
    QCOMPARE(strings.value("Memory Write"), QStringLiteral("MT"));
    QVERIFY(!strings.contains("Memory Tag"));
    QCOMPARE(strings.value("IF Shift"), QStringLiteral("IS0"));

    const int periodic = rig.beginReadArray("Rig/Periodic");
    QVERIFY(periodic > 0);
    for (int i = 0; i < periodic; ++i)
    {
        rig.setArrayIndex(i);
        const QString command = rig.value("Command").toString();
        QVERIFY2(strings.contains(command), qPrintable(command));
    }
    rig.endArray();
}

void Ft991aRigFileTest::widthsFollowTheNarrowSetting()
{
    QSettings rig(rigFile, QSettings::IniFormat);
    const int count = rig.beginReadArray("Rig/Widths");
    int ssb = 0;
    int cw = 0;
    for (int i = 0; i < count; ++i)
    {
        rig.setArrayIndex(i);
        const quint16 bands = rig.value("Bands").toString().toUShort(nullptr, 16);
        const int hz = rig.value("Hz").toInt();
        const bool isSsb = yaesuWidthAppliesToMode(bands, '2');
        const bool isCw = yaesuWidthAppliesToMode(bands, '3');
        QVERIFY(isSsb != isCw);
        QCOMPARE(yaesuWidthAppliesToMode(bands, 'C'), isCw); // DATA-U shares the CW table
        QCOMPARE(rig.value("Num").toInt(), isSsb ? ++ssb : ++cw);
        // SSB is narrow up to 1800 Hz, CW, RTTY and DATA up to 500 Hz.
        QCOMPARE(rig.value("Narrow", -1).toInt(), hz <= (isSsb ? 1800 : 500) ? 1 : 0);
    }
    rig.endArray();
    QCOMPARE(ssb, 21);
    QCOMPARE(cw, 17);
}

int runFt991aRigFileTests(int argc, char **argv)
{
    Ft991aRigFileTest test;
    return QTest::qExec(&test, argc, argv);
}

#include "tst_ft991arigfile.moc"
