import QtQuick
import QtTest
import "../../../home/configs/quickshell/services/internal/CavaParser.js" as CavaParser

TestCase {
    name: "CavaParser"

    function padded(values) {
        return values.concat(Array(CavaParser.barCount - values.length).fill(0));
    }

    function test_emptyAndNonnumericFieldsAreZero() {
        compare(CavaParser.parseFrame("1;;wat;4"), padded([1, 0, 0, 4]));
    }

    function test_clampsPadsAndTruncatesToBarCount() {
        compare(CavaParser.parseFrame("-4;20;101"), padded([0, 20, 100]));
        const full = Array.from({
            length: CavaParser.barCount
        }, (_, index) => index + 1);
        compare(CavaParser.parseFrame(full.join(";")), full);
        compare(CavaParser.parseFrame(full.concat(99).join(";")), full);
    }

    function test_partialChunksAndCrLfProduceOnlyCompleteRecords() {
        const first = CavaParser.consume("", "1;2;3\r");
        compare(first.frames, []);
        compare(first.buffer, "1;2;3\r");

        const second = CavaParser.consume(first.buffer, "\n4;5\n");
        compare(second.frames, [padded([1, 2, 3]), padded([4, 5])]);
        compare(second.buffer, "");
    }

    function test_multipleRecordsKeepTrailingPartialRecord() {
        const result = CavaParser.consume("", "1\n2;3\n4;");
        compare(result.frames, [padded([1]), padded([2, 3])]);
        compare(result.buffer, "4;");
    }
}
