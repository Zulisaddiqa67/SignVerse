package com.comsats.signverse

import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Test

class HandSideAssignmentTest {
    private fun hand(wristX: Double) = PslFeatures.Hand(DoubleArray(21) { wristX + it }, DoubleArray(21) { 100.0 + it })

    @Test
    fun distinctLabelsAreKept() {
        val r = hand(100.0)
        val l = hand(400.0)
        val (right, left) = PslFeatures.assignSides(listOf(Triple("left", 0.9f, l), Triple("right", 0.8f, r)))
        assertSame(r, right)
        assertSame(l, left)
    }

    @Test
    fun twoHandsWithTheSameLabelAreSplitByPosition() {
        val onImageLeft = hand(120.0)
        val onImageRight = hand(450.0)
        // Both labelled "right": previously the second hand was dropped.
        val (right, left) = PslFeatures.assignSides(
            listOf(Triple("right", 0.7f, onImageRight), Triple("right", 0.9f, onImageLeft)),
        )
        assertSame(onImageLeft, right)
        assertSame(onImageRight, left)
    }

    @Test
    fun singleHandKeepsItsLabel() {
        val h = hand(300.0)
        val (right, left) = PslFeatures.assignSides(listOf(Triple("left", 0.95f, h)))
        assertNull(right)
        assertSame(h, left)
    }

    @Test
    fun noHands() {
        val (right, left) = PslFeatures.assignSides(emptyList())
        assertNull(right)
        assertNull(left)
    }
}
